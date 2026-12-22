// Authenticated transport for the Adaptive Harness lifecycle (Macrolote 3b).
// Reached only through the existing native-continuation Issue/OIDC/Edge route; every decision stays in Supabase.
// The OIDC run identity becomes the occurrence's authority reference and the request hash is computed here:
// the request body can never supply either. Only native owner lanes can claim; no effect authority is granted.
import {verifyCiRun,type CiSubject,type GitHubReader} from "./verified_ci_run.ts";
type Payload = Record<string, unknown>;
type Rpc = (name: string, args: Payload) => Promise<{ result?: Payload; error?: Response }>;
type Identity = { method?: string; repository?: string; run_id?: string; workflow_sha?: string; workflow_ref?: string } | undefined;
type Respond = (body: Payload, status?: number) => Response;

export const HARNESS_LIFECYCLE_ACTION = "harness_lifecycle_v1";
const OPS = ["dispatch_status", "dispatch_claim", "dispatch_claim_exact", "recorded_step_repair_claim", "owner_declare", "stage_context", "transition_decide", "artifact_ref", "agent_resolve", "agent_bind", "agent_claim", "agent_result"] as const;
const NATIVE_LANES = new Set(["GPT_NATIVE", "CLAUDE_NATIVE"]);
const EVENTS = new Set(["ADMIT", "ENTER", "PRODUCE", "RESUME", "RETRY", "COMPLETE"]);
const OWNER_RE = /^[A-Za-z0-9:._#-]{3,160}$/;
const EXEC_RE = /^[A-Za-z0-9:._-]{3,200}$/;
const STEP_RE = /^[a-z][a-z0-9_]{1,80}$/;
const REF_RE = /^[A-Za-z][A-Za-z0-9+.-]*:\/\/\S{1,400}$/;

function canonical(v: unknown): string {
  if (Array.isArray(v)) return "[" + v.map(canonical).join(",") + "]";
  if (v && typeof v === "object") {
    return "{" + Object.keys(v as Payload).sort().map((k) => JSON.stringify(k) + ":" + canonical((v as Payload)[k])).join(",") + "}";
  }
  return JSON.stringify(v);
}
export async function requestSha256(body: Payload): Promise<string> {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(canonical(body)));
  return Array.from(new Uint8Array(d)).map((b) => b.toString(16).padStart(2, "0")).join("");
}
const obj = (v: unknown): Payload | null => (v && typeof v === "object" && !Array.isArray(v) ? v as Payload : null);

// Read a new run only after SQL resolves the exact claimed owner order.
export async function verifyRepairSuccessor(spec:Payload,gh:GitHubReader,backup?:GitHubReader,now?:()=>string):Promise<Payload>{
  const prior=obj(spec.prior_subject);
  const allowed=spec.allowed_paths;
  const runId=String(spec.run_id??"");
  const sha=/^[a-f0-9]{40}$/;
  const rejected=(reason:string):Payload=>({state:"REJECTED",verified:false,code:reason,run_id:runId});
  if(!prior||!sha.test(String(prior.head_sha))||!Array.isArray(allowed)||!allowed.length||allowed.some(p=>typeof p!=="string")
      ||! /^[1-9][0-9]{0,14}$/.test(runId)||runId===prior.run_id||
      typeof spec.order_receipt_sha256!=="string"||! /^[a-f0-9]{64}$/.test(spec.order_receipt_sha256))return rejected("CI_REPAIR_SUCCESSOR_UNVERIFIED");
  for(const reader of [gh,backup]){
    if(!reader)continue;
    try{
      const run=await reader("/actions/runs/"+runId);
      const head=String(run?.head_sha??"");
      if(!sha.test(head)||head===prior.head_sha||String(run?.id)!==runId)return rejected("CI_REPAIR_SUCCESSOR_UNVERIFIED");
      const compareRef="/compare/"+prior.head_sha+"..."+head;
      const cmp=await reader(compareRef);
      if(cmp?.status!=="ahead"||cmp?.base_commit?.sha!==prior.head_sha||cmp?.merge_base_commit?.sha!==prior.head_sha||
         !Array.isArray(cmp?.files)||cmp.files.length<1||cmp.files.length>=300||
         !Array.isArray(cmp?.commits)||cmp.commits.at(-1)?.sha!==head||cmp.total_commits!==cmp.commits.length||
         cmp.files.some((f:any)=>typeof f.filename!=="string"||!allowed.includes(f.filename)||!["modified","added"].includes(f.status))||
         new Set(cmp.files.map((f:any)=>f.filename)).size!==cmp.files.length)return rejected("CI_REPAIR_SUCCESSOR_SCOPE_INVALID");
      const subject={...prior,head_sha:head,run_id:runId,run_attempt:undefined,event:"pull_request"} as CiSubject;
      const result=await verifyCiRun({subject,gh:reader,now});
      if(result.state==="UNAVAILABLE")continue;
      if(result.state!=="VERIFIED")return {...result,run_id:runId};
      const proof={order_receipt_sha256:spec.order_receipt_sha256,from:prior,base_sha:prior.head_sha,merge_base_sha:cmp.merge_base_commit.sha,
        head_sha:head,run_id:runId,status:"ahead",paths:cmp.files.map((f:any)=>f.filename).sort()};
      // Keep the same approved reader identities recognized by the SQL gate.
      return {...result,run_id:runId,source:reader===gh?"SERVER_GITHUB_PUBLIC":"SERVER_BROKER_V2_INSTALLATION_READER",
        successor_proof:proof,source_refs:[...((result.source_refs as string[])??[]),compareRef]};
    }catch{/* availability may use the existing backup reader */}
  }
  return {state:"UNAVAILABLE",verified:false,code:"CI_READER_UNAVAILABLE",run_id:runId,read_failures:[]};
}

export async function handleHarnessLifecycle(body: Payload, rpc: Rpc, identity: Identity, respond: Respond, ci?:{gh:GitHubReader;backup?:GitHubReader;now?:()=>string}): Promise<Response> {
  const op = typeof body.op === "string" ? body.op : "";
  const bad = (code: string, status = 400) => respond({ outcome: "BLOCKED", code, op }, status);
  if (!(OPS as readonly string[]).includes(op)) return bad("HARNESS_LIFECYCLE_OP_UNSUPPORTED");
  if (!identity?.repository || !identity?.run_id) return op === "agent_resolve" ? respond({outcome:"FAIL",op,code:"GOVERNANCE_APPROVAL_AGENT_CALLER_MISMATCH",action:"Recover verified OIDC identity.",effect_authority:false},403) : bad("HARNESS_LIFECYCLE_OIDC_IDENTITY_REQUIRED", 403);
  const exec = typeof body.execution_id === "string" ? body.execution_id : "";
  const step = typeof body.step_id === "string" ? body.step_id : "";
  const call = async (name: string, args: Payload) => {
    const r = await rpc(name, args);
    if (r.error) return r.error;
    return respond({ outcome: "OK", op, result: r.result ?? null, effect_authority: false });
  };
  if (op === "dispatch_status") return await call("lf_harness_dispatch_status_v1", {});
  if (op === "recorded_step_repair_claim") {
    const fail=(code:string,action:string,status=409)=>respond({outcome:"BLOCKED",op,code,action,effect_authority:false},status);
    if (Object.keys(body).some(k=>!["action","op","execution_id","step_id","source_receipt_sha256"].includes(k)) ||
        !EXEC_RE.test(exec) || !STEP_RE.test(step) || typeof body.source_receipt_sha256!=="string" ||
        !/^[0-9a-f]{64}$/.test(body.source_receipt_sha256))
      return fail("API_DATA_CONTRACT_D07_DISPATCH_EXACT_INPUT_INVALID","Recover the exact failed-step receipt.",400);
    if (identity.method!=="GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1" ||
        !identity.workflow_ref || !/^[0-9a-f]{40}$/.test(identity.workflow_sha??"") || !/^[0-9]{1,30}$/.test(identity.run_id))
      return fail("SOURCE_AUTHORITY_PROVENANCE_D07_DISPATCH_EXACT_OIDC_REQUIRED","Recover the authenticated original native carrier.",403);
    const got=await rpc("lf_d07_recorded_step_recovery_v1",{p_execution_id:exec,p_step_id:step,
      p_source_receipt_sha256:body.source_receipt_sha256,p_repository:identity.repository,p_workflow_ref:identity.workflow_ref});
    const x=got.result;
    if (!got.error && x?.outcome==="CLAIMED" && x.effect_authority===false && x.execution_id===exec && x.cursor_step===step &&
        obj(x.repair_order)?.source_d06_receipt_sha256===body.source_receipt_sha256 && obj(x.repair_order)?.effect_authority===false &&
        obj(obj(x.repair_order)?.carrier)?.scope==="RECORDED_EVIDENCE_ONLY" &&
        Array.isArray(x.allowed_paths) && x.allowed_paths.length===0)
      return respond({outcome:"OK",op,result:x,effect_authority:false});
    const blockedOrder=obj(x?.order);
    return fail(String(x?.code??blockedOrder?.code??"DEPENDENCIES_D07_DISPATCH_EXACT_READBACK_UNAVAILABLE"),
      String(x?.action??blockedOrder?.action??"Reconsult the exact recorded rejection; preserve budget and identity."));
  }
  if (op === "dispatch_claim_exact") {
    const fail=(code:string,action:string,status=400)=>respond({outcome:"BLOCKED",op,code,action,effect_authority:false},status);
    const exactKeys=["action","op","execution_id","dispatch_id","lane","owner","order_receipt_sha256"];
    const lane=String(body.lane??""), owner=String(body.owner??""), receipt=String(body.order_receipt_sha256??"");
    if (Object.keys(body).some(k=>!exactKeys.includes(k)) || !EXEC_RE.test(exec) ||
        typeof body.lane!=="string" || !NATIVE_LANES.has(lane) || typeof body.owner!=="string" || !OWNER_RE.test(owner) ||
        typeof body.dispatch_id!=="number" || !Number.isSafeInteger(body.dispatch_id) || body.dispatch_id<1 ||
        typeof body.order_receipt_sha256!=="string" || !/^[a-f0-9]{64}$/.test(receipt))
      return fail("API_DATA_CONTRACT_D07_DISPATCH_EXACT_INPUT_INVALID","Recover the exact sealed owner order and receipt.");
    if (identity.method!=="GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1" ||
        !identity.workflow_ref || !/^[0-9a-f]{40}$/.test(identity.workflow_sha??"") || !/^[0-9]{1,30}$/.test(identity.run_id))
      return fail("SOURCE_AUTHORITY_PROVENANCE_D07_DISPATCH_EXACT_OIDC_REQUIRED","Recover the authenticated native carrier.",403);
    try {
      const got=await rpc("lf_harness_dispatch_claim_exact_v1",{p_execution_id:exec,p_dispatch_id:body.dispatch_id,
        p_lane:lane,p_owner:owner,p_order_receipt_sha256:receipt,p_repository:identity.repository});
      const x=got.result;
      if (got.error || !x || x.effect_authority!==false) return fail("DEPENDENCIES_D07_DISPATCH_EXACT_READBACK_UNAVAILABLE","Reconsult the same recorded order before its deadline.",409);
      if (x.outcome==="BLOCKED" && typeof x.code==="string" && typeof x.action==="string")
        return respond({outcome:"BLOCKED",op,result:x,code:x.code,action:x.action,effect_authority:false},409);
      if (x.outcome!=="CLAIMED" || x.schema_version!=="LF_D07_EXACT_CLAIM_V1" || x.execution_id!==exec ||
          x.dispatch_id!==body.dispatch_id || x.lane!==lane || x.owner!==owner ||
          x.repair_order_receipt_sha256!==receipt || obj(x.repair_order)?.effect_authority!==false || !Array.isArray(x.allowed_paths) ||
          !x.allowed_paths.length || x.allowed_paths.some(p=>typeof p!=="string" || !p.trim()))
        return fail("API_DATA_CONTRACT_D07_DISPATCH_EXACT_READBACK_INVALID","Reconcile the exact queue readback; no alternate claim.",409);
      return respond({outcome:"OK",op,result:x,effect_authority:false});
    } catch { return fail("DEPENDENCIES_D07_DISPATCH_EXACT_READBACK_UNAVAILABLE","Reconsult the same recorded order before its deadline.",409); }
  }
  if (op === "dispatch_claim" || op === "owner_declare") {
    const lane = typeof body.lane === "string" ? body.lane : "";
    const owner = typeof body.owner === "string" ? body.owner : "";
    if (!NATIVE_LANES.has(lane)) return bad("HARNESS_LIFECYCLE_NATIVE_LANE_REQUIRED");
    if (!OWNER_RE.test(owner)) return bad("HARNESS_LIFECYCLE_OWNER_INVALID");
    if (op === "dispatch_claim") return await call("lf_harness_dispatch_claim_v1", { p_lane: lane, p_owner: owner });
    if (!EXEC_RE.test(exec)) return bad("HARNESS_LIFECYCLE_EXECUTION_ID_INVALID");
    return await call("lf_execution_owner_declare_v1", { p_execution_id: exec, p_lane: lane, p_owner: owner });
  }

  if (["agent_bind","agent_claim","agent_result"].includes(op)) {
    const fail=(code:string,action:string,status:number)=>respond({outcome:"FAIL",op,code,action,effect_authority:false},status);
    const lane=typeof body.lane==="string"?body.lane:"";
    const owner=typeof body.owner==="string"?body.owner:"";
    const resultBody=obj(body.agent_result);
    const allowed=["action","op","execution_id","lane","owner",...(op==="agent_result"?["agent_result"]:[])];
    if(Object.keys(body).some(k=>!allowed.includes(k)) || !EXEC_RE.test(exec) ||
       !/^[A-Za-z0-9_:@./-]{1,160}$/.test(lane) || !OWNER_RE.test(owner) ||
       (op==="agent_result" && (!resultBody || new TextEncoder().encode(JSON.stringify(resultBody)).length>24000)))
      return fail("API_DATA_CONTRACT_P5_PACKET_MISMATCH","Send only the bounded receiver envelope and exact binding.",400);
    if(identity.method!=="GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1" ||
       !identity.workflow_ref || !/^[0-9a-f]{40}$/.test(identity.workflow_sha??"") ||
       !/^[0-9]{1,30}$/.test(identity.run_id))
      return fail("GOVERNANCE_APPROVAL_P5_RECEIVER_AUTH","Recover the verified OIDC identity.",403);
    try {
      const args:Payload={p_execution_id:exec,p_lane:lane,p_owner:owner,p_caller:{method:identity.method,
       repository:identity.repository,workflow_ref:identity.workflow_ref,workflow_sha:identity.workflow_sha,run_id:identity.run_id}};
      if(op==="agent_result")args.p_result=resultBody;
      const name=op==="agent_bind"?"lf_harness_agent_bind_v1":op==="agent_claim"?"lf_harness_agent_claim_v1":"lf_harness_agent_result_v1";
      const got=await rpc(name,args),x=got.result;
      const unavailable=()=>fail("AUDIT_P5_READBACK_REQUIRED","Recover the exact SQL receipt; do not assume claim or consumption.",409);
      if(got.error || !x || x.effect_authority!==false)return unavailable();
      const digest=(v:unknown)=>typeof v==="string" && /^[0-9a-f]{64}$/.test(v);
      if(x.outcome==="FAIL" && typeof x.code==="string" && typeof x.action==="string")
        return respond({outcome:"FAIL",op,result:x,effect_authority:false},409);
      if(x.outcome==="WAIT" && typeof x.action==="string" && typeof x.deadline==="string" &&
         Number.isFinite(Date.parse(x.deadline)) && Date.parse(x.deadline)>Date.now())
        return respond({outcome:"WAIT",op,result:x,effect_authority:false});
      if(op==="agent_bind" && x.outcome==="BOUND" && typeof x.idempotent==="boolean")
        return respond({outcome:"BOUND",op,result:x,effect_authority:false});
      if(op==="agent_claim" && x.outcome==="CLAIMED"){
        const packet=obj(x.packet),binding=obj(packet?.binding);
        if(!packet || packet.schema_version!=="LF_HARNESS_AGENT_PACKET_V1" || packet.effect_authority!==false ||
           binding?.execution_id!==exec || binding.lane!==lane || binding.owner!==owner ||
           !digest(x.packet_sha256) || !Number.isSafeInteger(binding.dispatch_id) ||
           !Number.isSafeInteger(binding.lease_fence) || !Number.isFinite(Date.parse(String(binding.lease_expires_at))))
          return unavailable();
        return respond({outcome:"CLAIMED",op,result:x,effect_authority:false});
      }
      if(op==="agent_result" && x.outcome==="CONSUMED" && x.execution_id===exec &&
         x.dispatch_id===obj(resultBody?.binding)?.dispatch_id && x.packet_sha256===resultBody?.packet_sha256 &&
         x.material_sha256===resultBody?.material_sha256 && digest(x.receipt_sha256) &&
         digest(x.recorder_row_sha256) && digest(x.transition_receipt_sha256))
        return respond({outcome:"CONSUMED",op,result:x,effect_authority:false});
      return unavailable();
    } catch { return fail("AUDIT_P5_READBACK_REQUIRED","Recover exact SQL receipt; never retry an uncertain effect.",409); }
  }
  if (op === "agent_resolve") {
    // P5a: read-only resolver; legacy owner_declare/dispatch_claim unchanged.
    // Identity comes only from the verified transport. No caller descriptor, activation, or identity.
    const fail=(code:string,action:string,status:number)=>respond({outcome:"FAIL",op,code,action,effect_authority:false},status);
    const lane=typeof body.lane==="string"?body.lane:"";
    const owner=typeof body.owner==="string"?body.owner:"";
    if (Object.keys(body).some(k=>!["action","op","execution_id","lane","owner"].includes(k)) ||
        !EXEC_RE.test(exec) || !/^[A-Za-z0-9_:@./-]{1,160}$/.test(lane) || !OWNER_RE.test(owner))
      return fail("API_DATA_CONTRACT_AGENT_REQUEST_INVALID","Send only the exact execution, lane and owner.",400);
    if (identity.method!=="GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1" ||
        !identity.workflow_ref || !/^[0-9a-f]{40}$/.test(identity.workflow_sha??"") ||
        !/^[0-9]{1,30}$/.test(identity.run_id))
      return fail("GOVERNANCE_APPROVAL_AGENT_CALLER_MISMATCH","Recover the verified OIDC carrier identity.",403);
    try {
      const got=await rpc("lf_harness_agent_resolve_v1",{p_execution_id:exec,p_lane:lane,p_owner:owner,
        p_caller:{method:identity.method,repository:identity.repository,workflow_ref:identity.workflow_ref,
          workflow_sha:identity.workflow_sha,run_id:identity.run_id}});
      const result=got.result;
      if(got.error || !result || result.schema_version!=="LF_HARNESS_AGENT_RESOLUTION_V1" ||
        result.execution_id!==exec || result.lane!==lane || result.effect_authority!==false ||
        !["RESOLVED","FAIL"].includes(String(result.outcome)) ||
        (result.outcome==="FAIL" && (result.component!==null || typeof result.code!=="string" || typeof result.action!=="string")) ||
        (result.outcome==="RESOLVED" && (!obj(result.component)||obj(result.validation_report)?.verdict!=="PASS")))
        return fail("DEPENDENCIES_AGENT_COMPONENT_UNAVAILABLE","Recover the exact resolver readback; do not dispatch.",409);
      return respond({outcome:result.outcome,op,result,effect_authority:false},result.outcome==="RESOLVED"?200:409);
    } catch { return fail("DEPENDENCIES_AGENT_COMPONENT_UNAVAILABLE","Recover the exact resolver readback; do not dispatch.",409); }
  }
  if (!EXEC_RE.test(exec)) return bad("HARNESS_LIFECYCLE_EXECUTION_ID_INVALID");
  if (op === "artifact_ref") {
    // Public Issue/Actions route: only an exact reference may cross this boundary.
    // Never return the carrier's material, raw RPC error, or caller-supplied extras.
    const ref = obj(body.artifact_ref);
    if (Object.keys(body).some(k => !["action","op","execution_id","artifact_ref"].includes(k))
      || !ref || Object.keys(ref).length !== 2 || typeof ref.key !== "string"
      || !/^typed:[A-Za-z0-9_.:-]{1,194}$/.test(ref.key)
      || typeof ref.sha256 !== "string" || !/^[0-9a-f]{64}$/.test(ref.sha256)) return bad("ARTIFACT_REFERENCE_INVALID");
    if (identity.method !== "GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1"
      || !identity.workflow_ref || !identity.workflow_sha || !/^[0-9a-f]{40}$/.test(identity.workflow_sha)
      || !/^[0-9]{1,30}$/.test(identity.run_id)) return bad("ARTIFACT_REFERENCE_OIDC_REQUIRED",403);
    try {
      const got = await rpc("lf_execution_artifact_carrier_v1", {
        p_execution_id: exec, p_caller: {method:identity.method,repository:identity.repository,
          workflow_ref:identity.workflow_ref,workflow_sha:identity.workflow_sha,run_id:identity.run_id},
        p_request: {op:"READ",key:ref.key,sha256:ref.sha256},
      });
      const x = got.result;
      if (got.error || !x || x.effect_authority !== false) return bad("ARTIFACT_REFERENCE_UNAVAILABLE",409);
      if (x.state === "ABSENT") return respond({outcome:"OK",op,result:{state:"ABSENT",key:ref.key,sha256:ref.sha256},effect_authority:false});
      if (x.state !== "PRESENT" || x.execution_id !== exec || x.key !== ref.key || x.sha256 !== ref.sha256
        || typeof x.seq !== "number" || !Number.isSafeInteger(x.seq) || x.seq < 1)
        return bad("ARTIFACT_REFERENCE_UNAVAILABLE",409);
      return respond({outcome:"OK",op,result:{state:"PRESENT",key:ref.key,sha256:ref.sha256,seq:x.seq},effect_authority:false});
    } catch { return bad("ARTIFACT_REFERENCE_UNAVAILABLE",409); }
  }
  if (!STEP_RE.test(step)) return bad("HARNESS_LIFECYCLE_STEP_ID_INVALID");
  const event = body.event === undefined || body.event === null ? null : String(body.event);
  if (event !== null && !EVENTS.has(event)) return bad("HARNESS_LIFECYCLE_EVENT_INVALID");
  if (op === "stage_context") return await call("lf_execution_stage_context_v1", { p_execution_id: exec, p_step_id: step, p_event: event });
  if (event === null) return bad("HARNESS_LIFECYCLE_EVENT_INVALID");
  const facts = body.facts === undefined ? {} : obj(body.facts);
  const refs = body.evidence_refs === undefined ? {} : obj(body.evidence_refs);
  if (!facts || !refs) return bad("HARNESS_LIFECYCLE_FACTS_INVALID");
  if (Object.values(refs).some((r) => typeof r !== "string" || !REF_RE.test(r))) return bad("HARNESS_LIFECYCLE_EVIDENCE_REF_INVALID");
  const occurrence: Payload = {
    authority_receipt_ref: `github-oidc://${identity.repository}/actions/runs/${identity.run_id}`,
    request_sha256: await requestSha256(body),
  };
  if (typeof body.event_id === "string" && REF_RE.test(body.event_id)) occurrence.event_id = body.event_id;
  // The only accepted caller CI input is an opaque run identifier. Never
  // forward claimed observations or reserved server trust material.
  if (["ci_run_observation","d06_ci_server","ci_run_id","source_verified","verified","expected_subject","admitted_recovery","recovery_handoff","successor_proof"].some(k=>Object.hasOwn(facts,k))
      || ["ci_run_observation","d06_ci_server","expected_subject","source_verified","verified","admitted_recovery","recovery_handoff","successor_proof"].some(k=>Object.hasOwn(body,k)))
    return bad("CI_CALLER_OBSERVATION_FORBIDDEN");
  const runId=body.ci_run_id==null?null:String(body.ci_run_id);
  if(runId!==null&&!/^[1-9][0-9]{0,14}$/.test(runId))return bad("CI_RUN_ID_INVALID");
  let server:Payload|undefined;
  if(ci||runId!==null){
    if(!ci)return bad("CI_SERVER_READER_UNAVAILABLE",409);
    const ctx=await rpc("lf_d06_ci_context_v1",{p_execution_id:exec,p_step_id:step,p_run_id:runId,p_observation:null});
    if(ctx.error)return ctx.error;
    const context=ctx.result;
    if(context?.state!=="NOT_APPLICABLE"){
      if(context?.state==="SUCCESSOR_PENDING"){
        const prior=obj(context.prior_subject);
        if(prior?.repository!==identity.repository)return bad("CI_REPOSITORY_IDENTITY_MISMATCH",403);
        server=await verifyRepairSuccessor(context,ci.gh,ci.backup,ci.now);
        if(server.state==="VERIFIED"){
          const checked=await rpc("lf_d06_ci_context_v1",{p_execution_id:exec,p_step_id:step,p_run_id:runId,
            p_observation:{observation:server.observation,successor_proof:server.successor_proof}});
          if(checked.error)return checked.error;
          if(checked.result?.g05_verified!==true||checked.result?.subject_verified!==true)
            server={state:"REJECTED",verified:false,code:"CI_REPAIR_SUCCESSOR_UNVERIFIED",run_id:runId};
        }
      }else if(context?.state!=="READY"||!context.subject){
        server={state:"REJECTED",verified:false,code:context?.code??"CI_SUBJECT_UNRESOLVED",run_id:runId};
      }else{
        const subject=context.subject as CiSubject;
        if(subject.repository!==identity.repository)return bad("CI_REPOSITORY_IDENTITY_MISMATCH",403);
        server=await verifyCiRun({subject,gh:ci.gh,backup:ci.backup,now:ci.now});
        server.run_id=subject.run_id;
        // Actual G05, not a TypeScript schema approximation. Re-read the
        // independent execution binding before invoking transition_decide.
        if(server.state==="VERIFIED"){
          const checked=await rpc("lf_d06_ci_context_v1",{p_execution_id:exec,p_step_id:step,p_run_id:subject.run_id,p_observation:server.observation});
          if(checked.error)return checked.error;
          if(checked.result?.g05_verified!==true||checked.result?.subject_verified!==true){
            server={state:"REJECTED",verified:false,code:"CI_G05_OR_SUBJECT_INVALID",run_id:subject.run_id};
          }
        }
      }
    }
  }
  // No truncation of a FAIL list. An oversize observation is rejected with
  // its exact source refs; D07 reads the full jobs endpoint, not an invented PASS.
  if(server&&new TextEncoder().encode(JSON.stringify({...facts,d06_ci_server:server})).length>14000){
    server={state:"REJECTED",verified:false,code:"CI_REPORT_OVERSIZE",run_id:server.run_id,source_refs:server.source_refs??[]};
  }
  const decided = await rpc("lf_execution_transition_decide_v1", {
    p_execution_id: exec, p_step_id: step, p_event: event, p_occurrence: occurrence, p_facts: server?{...facts,d06_ci_server:server}:facts, p_evidence_refs: refs,
  });
  if (decided.error) return decided.error;
  const result = decided.result ?? null;
  const envelope: Payload = {outcome:"OK",op,result,effect_authority:false};
  const ciResult = obj(result?.d06_ci), repair = obj(ciResult?.repair), occ = obj(result?.occurrence);
  const ownerOrder=obj(result?.d07_recovery);
  if (ownerOrder && result?.decision==="REPAIR" && ownerOrder.state==="DISPATCHED") {
    // This is the persisted owner-lane order, not a serialized actuator.
    // The existing claim route is the authority to accept the repair.
    return respond({...envelope,recovery_handoff:ownerOrder});
  }
  if (ownerOrder && result?.decision==="BLOCK" && ownerOrder.state==="BLOCKED") return respond(envelope);
  const digest = (x:unknown) => typeof x==="string" && /^[0-9a-f]{64}$/.test(x);
  // The production plan is read-only. Never serialize it as an admitted PG17
  // actuator or invent a budget/claim. The exact D06 receipt stays unchanged.
  if (result?.decision==="REPAIR" && ciResult?.decision==="CORREGIR" &&
      repair?.next_action==="D07_CORRECT_SAME_CARRIER" &&
      result.execution_id===exec && result.step_id===step && result.event===event &&
      result.effect_authority===false && ciResult.effect_authority===false &&
      repair.effect_authority===false && ciResult.legacy_gate_preserved===true &&
      ciResult.legacy_decision!=="BLOCK" && digest(result.receipt_sha256) &&
      digest(ciResult.receipt_sha256) && typeof occ?.event_id==="string" &&
      typeof ciResult.deadline==="string" && Number.isFinite(Date.parse(ciResult.deadline))) {
    let planState="UNAVAILABLE", ekbState="NOT_ATTESTED";
    try {
      const read=await rpc("lf_harness_recovery_plan_v1",{p_execution_id:exec});
      const plan=read.result, guide=obj(plan?.failure_guidance);
      if (!read.error && plan?.schema_version==="LF_HARNESS_RECOVERY_PLAN_V1" &&
          plan.execution_id===exec && plan.effect_authority===false) {
        planState=plan.status==="PLANNED" && plan.cursor===step &&
          plan.recovery_action==="CONTINUE_SAME_EXECUTION" ? "SAME_CURSOR_READ_ONLY" : "NOT_ELIGIBLE";
        if (planState==="SAME_CURSOR_READ_ONLY" &&
            guide?.schema_version==="LF_HARNESS_FAILURE_GUIDANCE_V1" &&
            guide.execution_id===exec && guide.step_id===step &&
            guide.effect_authority===false && guide.repair_authorized===false)
          ekbState="CURRENT_STEP_GUIDANCE_ONLY";
      }
    } catch { /* The normative receipt is still available. Do not claim admission. */ }
    envelope.recovery_handoff={
      state:"NOT_ADMITTED",code:"DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE",
      action:"Recover the competent same-carrier port and authoritative accumulated budget; do not transfer admission.",
      execution_id:exec,step_id:step,event_id:occ.event_id,run_id:ciResult.requested_run_id,
      transition_receipt_sha256:result.receipt_sha256,ci_receipt_sha256:ciResult.receipt_sha256,
      deadline:ciResult.deadline,plan_state:planState,budget:null,ekb_state:ekbState,
      effect_authority:false,
    };
  }
  return respond(envelope);
}

// Internal pipeline dependency only. Never accept the pin, approved content or
// writer identity from an Issue, lifecycle facts or a caller-provided verdict.
// The existing pipeline resolves its own authorized execution and occurrence.
export async function writeD07Learning(
  rpc: Rpc,
  authority: {
    resolve: () => Promise<{ executionId: string; receipt: string; pin: Payload; approved: Payload }>;
    read: (code: string, pattern: string) => Promise<Payload[]>;
  },
): Promise<Payload> {
  const {executionId, receipt, pin, approved} = await authority.resolve();
  const record = obj(pin.record);
  const verification = obj(record?.revalidation);
  const learning = obj(record?.learning);
  const digest = (v: unknown) => typeof v === "string" && /^[a-f0-9]{64}$/.test(v);
  const code = approved.codigo, pattern = approved.patron;
  if (!EXEC_RE.test(executionId) || !digest(receipt) || !digest(pin.reservation_sha256) ||
      record?.state !== "REVALIDATED" || !digest(record.ekb_sha256) || !digest(record.error_sha256) ||
      !digest(record.artifact_sha256) || !digest(verification?.artifact_sha256) ||
      verification?.artifact_sha256 === record.artifact_sha256 ||
      verification?.terminal !== true || verification.verified !== true || verification.outcome !== "PASS" ||
      learning?.phase !== "PROPOSE_GOVERNED_LEARNING" || !digest(learning.contract_sha256) ||
      typeof code !== "string" || !/^[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+$/.test(code) ||
      typeof pattern !== "string" || !pattern.trim() ||
      typeof approved.causa_raiz !== "string" || !approved.causa_raiz.trim() ||
      typeof approved.evidencia !== "string" || !approved.evidencia.trim() ||
      approved.source_ref !== verification.evidence_ref || typeof approved.source_ref !== "string" ||
      !REF_RE.test(approved.source_ref)) throw new Error("GOVERNANCE_APPROVAL_D07_EKB_PROOF_REQUIRED");

  const marker = "[D07:" + receipt + "]";
  const matches = (row: Payload) => row.codigo === code && row.patron === pattern &&
    row.causa_raiz === approved.causa_raiz && row.prevencion === approved.prevencion &&
    row.validacion === approved.validacion && ["ACTIVO","ACTIVE"].includes(String(row.estado).toUpperCase());
  const contains = (row: Payload) => typeof row.evidencia === "string" && row.evidencia.split("\n").includes(marker);
  const prior = await authority.read(code, pattern);
  if (prior.length > 1 || (prior.length === 1 && !matches(prior[0]))) throw new Error("API_DATA_CONTRACT_D07_EKB_CAUSE_CONFLICT");
  if (prior.length && contains(prior[0])) return {status:"ALREADY_RECORDED", code, receipt};
  const writer = await rpc("lf_write_pipeline_ekb_v1", {
    p_operation_code:"ESCRITURA_BASE_CONOCIMIENTO_LF", p_execution_id:executionId,
    p_error:{...approved, evidencia:approved.evidencia+"\n"+marker},
  });
  if (writer.error || writer.result?.writer !== "public.lf_write_pipeline_ekb_v1" ||
      !writer.result.event_id || writer.result.error_code !== code ||
      writer.result.classification !== (prior.length ? "RECURRENCE" : "NEW_ERROR") ||
      obj(writer.result.readback)?.source_ref !== approved.source_ref) throw new Error("GOVERNANCE_APPROVAL_D07_EKB_WRITER_REJECTED");
  const rows = await authority.read(code, pattern);
  if (rows.length !== 1 || !matches(rows[0]) || !contains(rows[0]) ||
      rows[0].source_ref !== approved.source_ref || rows[0].frecuencia !== writer.result.frequency_after)
    throw new Error("API_DATA_CONTRACT_D07_EKB_READBACK_FAILED");
  return {status:"RECORDED",code,receipt,event_id:writer.result.event_id};
}

