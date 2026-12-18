// Authenticated transport for the Adaptive Harness lifecycle (Macrolote 3b).
// Reached only through the existing native-continuation Issue/OIDC/Edge route; every decision stays in Supabase.
// The OIDC run identity becomes the occurrence's authority reference and the request hash is computed here:
// the request body can never supply either. Only native owner lanes can claim; no effect authority is granted.
type Payload = Record<string, unknown>;
type Rpc = (name: string, args: Payload) => Promise<{ result?: Payload; error?: Response }>;
type Identity = { method?: string; repository?: string; run_id?: string; workflow_sha?: string; workflow_ref?: string } | undefined;
type Respond = (body: Payload, status?: number) => Response;

export const HARNESS_LIFECYCLE_ACTION = "harness_lifecycle_v1";
const OPS = ["dispatch_status", "dispatch_claim", "owner_declare", "stage_context", "transition_decide", "artifact_ref", "agent_resolve", "agent_bind", "agent_claim", "agent_result"] as const;
const NATIVE_LANES = new Set(["GPT_NATIVE", "CLAUDE_NATIVE"]);
const EVENTS = new Set(["ADMIT", "ENTER", "PRODUCE", "RESUME", "RETRY", "COMPLETE"]);
const OWNER_RE = /^[A-Za-z0-9:._#-]{3,160}$/;
const EXEC_RE = /^[A-Za-z0-9:._-]{3,200}$/;
const STEP_RE = /^[a-z][a-z0-9_]{1,80}$/;
const REF_RE = /^[A-Za-z][A-Za-z0-9+.-]*:\/\/\S{1,400}$/;

// RFC 8785 JSON data-model validation before binding transport identity.
// Same canonical bytes as before for valid inputs; invalid strings/numbers
// must not silently hash as another value.
function canonicalString(s: string): string {
  for (let i = 0; i < s.length; i++) {
    const u = s.charCodeAt(i);
    if (u >= 0xd800 && u <= 0xdbff) {
      const low = s.charCodeAt(++i);
      if (!(low >= 0xdc00 && low <= 0xdfff)) throw new Error("JCS_LONE_SURROGATE");
    } else if (u >= 0xdc00 && u <= 0xdfff) throw new Error("JCS_LONE_SURROGATE");
  }
  return JSON.stringify(s);
}
function canonical(v: unknown): string {
  if (v === null || typeof v === "boolean") return JSON.stringify(v);
  if (typeof v === "number") {
    if (!Number.isFinite(v)) throw new Error("JCS_NON_FINITE_NUMBER");
    return JSON.stringify(v);
  }
  if (typeof v === "string") return canonicalString(v);
  if (Array.isArray(v)) {
    const items: string[] = [];
    for (let i = 0; i < v.length; i++) {
      if (!Object.hasOwn(v, i)) throw new Error("JCS_UNSUPPORTED_VALUE");
      items.push(canonical(v[i]));
    }
    return "[" + items.join(",") + "]";
  }
  if (v && typeof v === "object" &&
      (Object.getPrototypeOf(v) === Object.prototype || Object.getPrototypeOf(v) === null)) {
    return "{" + Object.keys(v as Payload).sort().map((k) => canonicalString(k) + ":" + canonical((v as Payload)[k])).join(",") + "}";
  }
  throw new Error("JCS_UNSUPPORTED_VALUE");
}
export async function requestSha256(body: unknown): Promise<string> {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(canonical(body)));
  return Array.from(new Uint8Array(d)).map((b) => b.toString(16).padStart(2, "0")).join("");
}
const obj = (v: unknown): Payload | null => (v && typeof v === "object" && !Array.isArray(v) ? v as Payload : null);

export async function handleHarnessLifecycle(body: Payload, rpc: Rpc, identity: Identity, respond: Respond): Promise<Response> {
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
  let requestHash: string;
  try { requestHash = await requestSha256(body); }
  catch { return bad("HARNESS_LIFECYCLE_REQUEST_CANONICAL_INVALID"); }
  const occurrence: Payload = {
    authority_receipt_ref: `github-oidc://${identity.repository}/actions/runs/${identity.run_id}`,
    request_sha256: requestHash,
  };
  if (typeof body.event_id === "string" && REF_RE.test(body.event_id)) occurrence.event_id = body.event_id;
  return await call("lf_execution_transition_decide_v1", {
    p_execution_id: exec, p_step_id: step, p_event: event, p_occurrence: occurrence, p_facts: facts, p_evidence_refs: refs,
  });
}
