// Exercise bounded profile continuation/OIDC security in the existing Edge test lane.
// Existing CP2 CI entry also qualifies every caller test module; no new workflow.
import "./profile_continuation_test.ts";
import "./caller_test.ts";
import "./harness_lifecycle_test.ts";
import "./nucleo_rule_test.ts";
// The CP2 CI carrier exercises isolated Stage 06/07 no-write and writer tests.
import "./router_stage6_stage7_test.ts";
// Transport preflight contract tests run within the existing authorized CP2 lane.
import "../_shared/lf_ig_transport_guard_v1_test.ts";
import {validateLfIgTransport} from "../_shared/lf_ig_transport_guard_v1.ts";
Deno.test("CP2: reject semantic sha inside native profile_output RAW before transport", () => {
  for (const key of ["semantic_receipt_sha256","catalog_sha256","request_sha256"]) {
    const fault=validateLfIgTransport("PROFILE_NATIVE_OUTPUT",{
      action:"profile_native_continue_v1",execution_id:"EXEC-PROFILE-GATE2-ABC",
      profile_output:{source_text:"canonico",[key]:"untrusted"}
    },["execution_id","profile_output"]);
    if(!fault || fault.field!=="profile_output."+key ||
      fault.downstream_call_attempted!==false)throw new Error("PROFILE_RAW_SEMANTIC_FIELD_NOT_BLOCKED:"+key);
  }
});
import {cp2Context,executeCp2,Cp2Fault,CP2_EXECUTE_ACTION,CP2_PREFLIGHT_ACTION} from "./cp2_edge_bridge.ts";

const IDS=[1,2,3,5,43,51,52,53,54,55,56,57,58];
const release={version:"1.1.0",previous_version:"1.0.0",manifest_sha256:"a".repeat(64)};
const config={supabaseUrl:"https://example.supabase.co",serviceRoleKey:"test-only",recurationTimeoutMs:1000};
function assert(ok: unknown, label="ASSERT_FAIL") {if(!ok)throw new Error(label);}
function eq(a: unknown,b: unknown) {
  if(JSON.stringify(a)!==JSON.stringify(b))throw new Error("EXPECTED "+JSON.stringify(b)+" GOT "+JSON.stringify(a));
}
function harness(opts:{allow?:boolean,edgeStatus?:string,attestStatus?:string,
  afterRun?:number,scope?:number[],providerReject?:string,runId?:number}={}){
  const calls:{route:string;body:Record<string,unknown>}[]=[];
  const run=opts.runId??4242;
  const request=async(input:string|URL|Request,init?:RequestInit):Promise<Response>=>{
    const url=String(input);
    const body=init?.body?JSON.parse(String(init.body)):{};
    const route=new URL(url).pathname;
    calls.push({route,body});
    if(opts.providerReject===route)return new Response('{"code":"DENIED"}',{status:403});
    let out:unknown={};
    if(route.endsWith("/fn_ig_m105_cp2_dispatch_context_v1"))
      out={status:"AUTHORIZED_CONTEXT",dispatch_permitted:opts.allow!==false,
           scope:{schema_version:"M105_SCOPE_SNAPSHOT_V1",screen_ids:opts.scope??IDS},release};
    else if(route.endsWith("/functions/v1/input-governance-agent-v1"))
      out={result:{status:opts.edgeStatus??"BLOCKED",run_id:run}};
    else if(route.endsWith("/fn_ig_m105_cp2_screen_readback_v1"))
      out=[{run_id:calls.filter(c=>c.route.endsWith("/fn_ig_m105_cp2_screen_readback_v1")).length===1?run:opts.afterRun??run,
            cp2_verdict:"PASS_CP2",technical_verdict:"PASS_TECNICO"}];
    else if(route.endsWith("/fn_ig_m105_cp2_attest_run_v1"))
      out={status:opts.attestStatus??"PERSISTED_VERIFIED",run_id:run,receipt_id:700};
    else throw new Error("UNEXPECTED_ROUTE "+route);
    return new Response(JSON.stringify(out),{status:200,headers:{"content-type":"application/json"}});
  };
  return {calls,request};
}
async function fault(p:Promise<unknown>,code:string){
  try{await p;throw new Error("FAIL_OPEN_EXPECTED_"+code);}
  catch(e){if(!(e instanceof Cp2Fault)||e.code!==code)throw e;}
}
Deno.test("CP2 OIDC canonical preflight returns exact authoritative 13 screen scope",async()=>{
  const h=harness();
  const out=await executeCp2(config,h.request,CP2_PREFLIGHT_ACTION,{action:CP2_PREFLIGHT_ACTION});
  eq(out.status,200);eq(out.result.pantalla_ids,IDS);
  assert(h.calls.length===1);
  assert(!h.calls.some(c=>c.route.includes("/functions/")));
});
Deno.test("CP2 absent release authorization fails before ANY Edge or receipt",async()=>{
  const h=harness({allow:false});
  await fault(executeCp2(config,h.request,CP2_EXECUTE_ACTION,
       {action:CP2_EXECUTE_ACTION,pantalla_id:58}),"CP2_AUTHENTIC_RELEASE_OR_SIGNED_AUTHORITY_MISSING");
  eq(h.calls.length,1);
});
Deno.test("CP2 signed receipt and two canonical matching readbacks are mandatory for success",async()=>{
  const h=harness();
  const out=await executeCp2(config,h.request,CP2_EXECUTE_ACTION,
    {action:CP2_EXECUTE_ACTION,pantalla_id:58});
  eq(out.status,200);eq(out.result.outcome,"VERIFIED_EDGE_RUN");
  eq(out.result.signed_receipt_id,700);
  eq(h.calls.map(x=>x.route.split("/").pop()),[
    "fn_ig_m105_cp2_dispatch_context_v1",
    "input-governance-agent-v1",
    "fn_ig_m105_cp2_screen_readback_v1",
    "fn_ig_m105_cp2_attest_run_v1",
    "fn_ig_m105_cp2_screen_readback_v1"]);
});
Deno.test("CP2 semantic BLOCKED stays valid if independently attested and CP2 verdict passes",async()=>{
  const h=harness({edgeStatus:"BLOCKED"});
  const out=await executeCp2(config,h.request,CP2_EXECUTE_ACTION,
      {action:CP2_EXECUTE_ACTION,pantalla_id:1});
  eq(out.status,200);
});
Deno.test("CP2 invalid signed receipt fails without PASS",async()=>{
  const h=harness({attestStatus:"REJECTED"});
  await fault(executeCp2(config,h.request,CP2_EXECUTE_ACTION,
      {action:CP2_EXECUTE_ACTION,pantalla_id:1}),"CP2_INDEPENDENT_SIGNED_RECEIPT_REQUIRED");
});
Deno.test("CP2 edge run not equal to latest canonical run fails",async()=>{
  const h=harness({afterRun:999});
  await fault(executeCp2(config,h.request,CP2_EXECUTE_ACTION,
    {action:CP2_EXECUTE_ACTION,pantalla_id:1}),"CP2_POST_ATTEST_RUN_MISMATCH");
});
Deno.test("CP2 rejects screen not in frozen scope without Edge invocation",async()=>{
  const h=harness();
  await fault(executeCp2(config,h.request,CP2_EXECUTE_ACTION,
      {action:CP2_EXECUTE_ACTION,pantalla_id:999}),"CP2_SCREEN_OUTSIDE_FROZEN_COHORT");
  eq(h.calls.length,1);
});
Deno.test("CP2 rejects altered 13-screen frozen scope",async()=>{
  const h=harness({scope:IDS.slice(1)});
  await fault(cp2Context(config,h.request),"CP2_AUTHORITY_SCOPE_OR_RELEASE_DRIFT");
});
Deno.test("CP2 requires current exact provider and fails closed on RPC reject",async()=>{
  const h=harness({providerReject:"/rest/v1/rpc/fn_ig_m105_cp2_dispatch_context_v1"});
  await fault(cp2Context(config,h.request),"CP2_CANONICAL_PROVIDER_REJECTED");
});
Deno.test("CP2 continuation never issues false receipt",async()=>{
  const h=harness({edgeStatus:"VALIDATOR_RESUME_REQUIRED"});
  const o=await executeCp2(config,async(input,init)=>{
    const url=String(input);
    if(url.endsWith("/functions/v1/input-governance-agent-v1"))
      return new Response(JSON.stringify({status:"VALIDATOR_RESUME_REQUIRED",result:{status:"VALIDATOR_RESUME_REQUIRED",run_id:4242}}),{status:202});
    return h.request(input,init);
  },CP2_EXECUTE_ACTION,{action:CP2_EXECUTE_ACTION,pantalla_id:1});
  eq(o.status,202);eq(o.result.outcome,"CONTINUATION_REQUIRED");
  assert(!h.calls.some(c=>c.route.includes("attest_run_v1")));
});


// Focused ticket regression in the existing unfiltered Edge bridge test runner.
// No workflow/filter change. This exercises createHandler, with mocked SQL and Agent,
// not the real Supabase runtime or an independent judge.
import { createHandler } from "./caller.ts";
const PROFILE_TICKET_FOR_TEST = "11111111-2222-4333-8444-555555555555";
const PROFILE_EXECUTION_FOR_TEST = "EXEC-PROFILE-RUNTIME-11111111-2222-3333-4444-555555555555";
const PROFILE_RUNTIME_FOR_TEST = {
  action: "input_readiness_context_pack_runtime_v1",
  execution_id: PROFILE_EXECUTION_FOR_TEST,
  pantalla_id: 51,
};
function ticketBridgeHarness(options: { valid?: boolean; agentState?: string; directStatus?: string; readyOverrides?: Record<string, unknown>; agentHttp?: number; findings?: unknown[] } = {}) {
  const repo = "cristhianlujan/claude-persona-lf-patch";
  const ref = "refs/heads/main";
  const env: Record<string, string> = {
    SUPABASE_URL: "https://project.supabase.co",
    SUPABASE_SERVICE_ROLE_KEY: "test-only",
    LF_CALLER_REPOSITORY: repo,
    LF_CALLER_REPOSITORY_ID: "1244397752",
    LF_CALLER_RECURATION_REF: ref,
    LF_CALLER_RECURATION_WORKFLOW_REF: `${repo}/.github/workflows/lf-input-governance-recurate.yml@${ref}`,
    LF_CALLER_RECURATION_DISPATCH_WORKFLOW_REF: `${repo}/.github/workflows/lf-input-governance-recurate-dispatch.yml@${ref}`,
    LF_CALLER_RECURATION_WORKFLOW_NAME: "LF Input Governance Recuration",
    LF_CALLER_INPUT_GOVERNANCE_SLUG: "input-governance-agent-v1",
    LF_CALLER_PROFILE_CREATOR_SLUG: "run-creacion-perfil-lf",
    LF_CALLER_RECURATION_TIMEOUT_MS: "149000",
    LF_CALLER_DEFAULT_TIMEOUT_MS: "120000",
  };
  const calls: Array<{ url: string; body: Record<string, unknown> }> = [];
  const handler = createHandler({
    getEnv: (key) => env[key],
    jwks: {},
    jwtVerifyFn: async () => { throw new Error("TEST_UNEXPECTED_OIDC_PATH"); },
    fetchFn: async (input, init) => {
      const url = String(input);
      const body = typeof init?.body === "string" ? JSON.parse(init.body) : {};
      calls.push({ url, body });
      let status = 200;
      let result: Record<string, unknown>;
      if (url.endsWith("/rest/v1/rpc/lf_profile_input_governance_runtime_ticket_consume_v1")) {
        result = options.valid === false
          ? { authorized: false, code: "PROFILE_IG_RUNTIME_TICKET_INVALID_OR_EXPIRED" }
          : { authorized: true, execution_id: body.p_execution_id, pantalla_id: body.p_pantalla_id, consumer: "CONTEXT_PACK" };
      } else if (url.endsWith("/functions/v1/input-governance-agent-v1")) {
        if (body.ticket !== PROFILE_TICKET_FOR_TEST) {
          status = 403;
          result = { error: "IG_PROFILE_TICKET_REQUIRED" };
        } else {
          result = { ...(options.directStatus ? {status:options.directStatus} : {}),
            result: { status: options.agentState ?? "READY", run_id: 10051,
              pantalla_id:51,consumer:"CONTEXT_PACK",
              execution_mode:"REUSE_COMPLETED_CURRENT_RUN",
              generated_at:new Date().toISOString(),
              ...(options.readyOverrides ?? {}),
              findings:options.findings ?? [] } };
          status=options.agentHttp ?? 200;
        }
      } else {
        throw new Error("TEST_UNEXPECTED_ROUTE " + url);
      }
      return new Response(JSON.stringify(result), { status, headers: { "content-type": "application/json" } });
    },
  });
  async function invoke(ticket: string) {
    const response = await handler(new Request("https://caller.test", {
      method: "POST",
      headers: { "content-type": "application/json", "x-lf-profile-runtime-ticket": ticket },
      body: JSON.stringify(PROFILE_RUNTIME_FOR_TEST),
    }));
    const payload = await response.json();
    return { response, payload };
  }
  return { calls, invoke };
}
Deno.test("ticket bridge: consumed UUID is forwarded unchanged to Agent", async () => {
  const h = ticketBridgeHarness();
  const { response, payload } = await h.invoke(PROFILE_TICKET_FOR_TEST);
  eq(response.status, 200);
  eq(payload.outcome, "TERMINAL");
  eq(payload.caller.method, "EJECUCION_PERFIL_LF_RUNTIME_TICKET_V1");
  eq(payload.caller.router_reentry, false);
  const consumed = h.calls.filter(c => c.url.endsWith("/rest/v1/rpc/lf_profile_input_governance_runtime_ticket_consume_v1"));
  eq(consumed.length, 1);
  eq(consumed[0].body.p_ticket, PROFILE_TICKET_FOR_TEST);
  eq(consumed[0].body.p_execution_id, PROFILE_EXECUTION_FOR_TEST);
  const edge = h.calls.filter(c => c.url.endsWith("/functions/v1/input-governance-agent-v1"));
  eq(edge.length, 1);
  eq(edge[0].body, { pantalla_id: 51, consumer: "CONTEXT_PACK", ticket: PROFILE_TICKET_FOR_TEST });
});
Deno.test("ticket bridge: malformed and expired tickets block before Agent", async () => {
  const malformed = ticketBridgeHarness();
  const bad = await malformed.invoke("bad-ticket");
  eq(bad.response.status, 401);
  eq(bad.payload.code, "PROFILE_RUNTIME_TICKET_INVALID");
  eq(malformed.calls.length, 0);
  const expired = ticketBridgeHarness({ valid: false });
  const denied = await expired.invoke(PROFILE_TICKET_FOR_TEST);
  eq(denied.response.status, 403);
  eq(denied.payload.code, "PROFILE_IG_RUNTIME_TICKET_INVALID_OR_EXPIRED");
  assert(!expired.calls.some(c => c.url.endsWith("/functions/v1/input-governance-agent-v1")));
});
Deno.test("ticket bridge: Validator continuation stays bound to ticket without queue", async () => {
  const h = ticketBridgeHarness({ agentState: "VALIDATOR_RESUME_REQUIRED" });
  const { response, payload } = await h.invoke(PROFILE_TICKET_FOR_TEST);
  eq(response.status, 202);
  eq(payload.outcome, "CONTINUATION_REQUIRED");
  eq(payload.code, "IG_CONTEXT_PACK_VALIDATOR_RESUME_REQUIRED");
  eq(payload.queue_required, false);
  eq(payload.polling_required, false);
  assert(h.calls.some(c => c.url.endsWith("/functions/v1/input-governance-agent-v1") && c.body.ticket === PROFILE_TICKET_FOR_TEST));
});

Deno.test("LF-AUD-UI-04 executable negative: outer BLOCKED with inner READY stays 409",async()=>{
  const h=ticketBridgeHarness({directStatus:"BLOCKED",agentState:"READY"});
  const o=await h.invoke(PROFILE_TICKET_FOR_TEST);
  eq(o.response.status,409);
  eq(o.payload.code,"IG_CONTEXT_PACK_BLOCKED");
  eq(o.payload.terminal_status,"BLOCKED");
});

Deno.test("LF-AUD-UI-04 executable negative: HUMAN with inner READY stays 409",async()=>{
  const h=ticketBridgeHarness({directStatus:"HUMAN_DECISION_REQUIRED",agentState:"READY"});
  const o=await h.invoke(PROFILE_TICKET_FOR_TEST);
  eq(o.response.status,409);
  eq(o.payload.code,"IG_CONTEXT_PACK_HUMAN_DECISION_REQUIRED");
});

Deno.test("LF-AUD-UI-03 executable negative: READY missing run ID is 409",async()=>{
  const h=ticketBridgeHarness({readyOverrides:{run_id:null}});
  const o=await h.invoke(PROFILE_TICKET_FOR_TEST);
  eq(o.response.status,409);
  eq(o.payload.code,"IG_CONTEXT_PACK_READY_IDENTITY_INVALID");
});

Deno.test("LF-AUD-UI-03 executable negative: READY consumer mismatch is 409",async()=>{
  const h=ticketBridgeHarness({readyOverrides:{consumer:"STORY_CREATOR"}});
  const o=await h.invoke(PROFILE_TICKET_FOR_TEST);
  eq(o.response.status,409);
  eq(o.payload.code,"IG_CONTEXT_PACK_READY_IDENTITY_INVALID");
});

Deno.test("LF-AUD-UI-03 executable negative: historical READY generated_at is stale",async()=>{
  const h=ticketBridgeHarness({readyOverrides:{generated_at:"2020-01-01T00:00:00Z"}});
  const o=await h.invoke(PROFILE_TICKET_FOR_TEST);
  eq(o.response.status,409);
  eq(o.payload.code,"IG_CONTEXT_PACK_READY_CURRENTNESS_UNVERIFIED");
});

Deno.test("LF-AUD-UI-03 executable positive: bound fresh READY continues",async()=>{
  const h=ticketBridgeHarness();
  const o=await h.invoke(PROFILE_TICKET_FOR_TEST);
  eq(o.response.status,200);
  eq(o.payload.run_id,10051);
});

Deno.test("LF-AUD-UI-03 executable negative: foreign screen blocked without foreign RAW",async()=>{
  const h=ticketBridgeHarness({agentState:"BLOCKED",readyOverrides:{pantalla_id:52}});
  const o=await h.invoke(PROFILE_TICKET_FOR_TEST);
  eq(o.response.status,409);
  eq(o.payload.code,"IG_CONTEXT_PACK_SCREEN_SCOPE_MISMATCH");
  assert(o.payload.result===undefined,"Foreign governance RAW must not be disclosed");
});

Deno.test("LF-AUD-UI-05 executable negative: HTTP 409 BLOCKED retains full findings",async()=>{
  const findings=[{code:"FAMILY_GAP",family_code:"SECURITY"},
                  {code:"SOURCE_STALE",family_code:"AUDIT"}];
  const h=ticketBridgeHarness({agentState:"BLOCKED",agentHttp:409,findings});
  const o=await h.invoke(PROFILE_TICKET_FOR_TEST);
  eq(o.response.status,409);
  eq(o.payload.outcome,"BLOCKED");
  eq(o.payload.code,"IG_CONTEXT_PACK_BLOCKED");
  eq(o.payload.result.result.findings,findings);
});

Deno.test("LF-AUD-UI-05 executable negative: invalid 409 READY must not authorize",async()=>{
  const h=ticketBridgeHarness({agentState:"READY",agentHttp:409});
  const o=await h.invoke(PROFILE_TICKET_FOR_TEST);
  assert(o.response.status!==200);
  assert(o.payload.outcome!=="TERMINAL");
});
