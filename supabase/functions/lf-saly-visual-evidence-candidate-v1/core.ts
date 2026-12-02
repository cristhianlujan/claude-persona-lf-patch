// Allowlisted RPCs for the owner-authorized experimental orders only.
// No publish, delivery, generic RPC, direct table access, or credential exposure.
type Row=Record<string,unknown>;
type Rpc=(fn:string,args:Row)=>Promise<unknown>;
const ORDERS=new Set([28,29,30,31]); // OWNER_APPROVED_EXPERIMENT_20261202, not global engine policy.
export class GatewayError extends Error {
  constructor(code:string,public status=409){super(code);}
}
function require(ok:unknown,code:string,status=400):asserts ok {if(!ok)throw new GatewayError(code,status);}
function isRow(x:unknown):x is Row {return x!==null&&typeof x==="object"&&!Array.isArray(x);}
function exact(x:Row,keys:string[]){require(Object.keys(x).length===keys.length&&keys.every(k=>Object.hasOwn(x,k)),"REQUEST_FIELD_NOT_ALLOWED");}
async function sha(s:string){
  const d=await crypto.subtle.digest("SHA-256",new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map(b=>b.toString(16).padStart(2,"0")).join("");
}
export async function dispatch(body:unknown,rpc:Rpc):Promise<unknown>{
  require(isRow(body),"REQUEST_OBJECT_REQUIRED");
  require(typeof body.order_id==="number"&&ORDERS.has(body.order_id),"V44_ORDER_NOT_AUTHORIZED",403);
  const order=body.order_id;
  if(body.action==="KNOWLEDGE"){
    exact(body,["action","order_id","phase"]);
    require(body.phase==="DESIGN"||body.phase==="RENDER"||body.phase==="QA","V44_PHASE_INVALID");
    const result=await rpc("lf_saly_visual_knowledge_context_v2",{p_order_id:order,p_phase:body.phase,p_dimensions:null});
    require(isRow(result)&&result.order_id===order&&Number.isInteger(result.item_id)&&typeof result.spec_sha256==="string"&&/^[0-9a-f]{64}$/.test(result.spec_sha256),"V44_CONTEXT_READBACK",409);
    const k=result.knowledge;
    require(isRow(k)&&k.schema==="VISUAL_KNOWLEDGE_LOOKUP_V2"&&k.business==="SALY"&&k.phase===body.phase&&Array.isArray(k.prevention_candidates)&&k.prevention_candidate_count===k.prevention_candidates.length,"V44_KNOWLEDGE_READBACK",409);
    return result;
  }
  if(body.action==="FAILURE_SOURCES"){
    exact(body,["action","order_id"]);
    const result=await rpc("lf_saly_visual_failure_sources_v1",{p_order_id:order});
    require(isRow(result)&&result.order_id===order&&Array.isArray(result.failures),"V44_FAILURE_SOURCE_READBACK",409);
    return result;
  }
  if(body.action==="FAILURE_RECORD"){
    exact(body,["action","order_id","failure_text"]);
    require(typeof body.failure_text==="string"&&new TextEncoder().encode(body.failure_text).length<=65536,"V44_FAILURE_TEXT_REQUIRED");
    let fact:unknown;
    try{fact=JSON.parse(body.failure_text);}catch{throw new GatewayError("V44_FAILURE_JSON_INVALID",400);}
    require(isRow(fact)&&fact.order_id===order&&fact.schema==="VISUAL_OPERATIONAL_FAILURE_V1"&&fact.kind==="WORKFLOW_FAILURE"&&fact.cause_status==="UNRESOLVED"&&fact.spec_sha256===null&&fact.creative_attempt===null,"V44_FAILURE_SCOPE");
    const expected=await sha(body.failure_text);
    const result=await rpc("lf_saly_visual_failure_record_v1",{p:{order_id:order,failure_text:body.failure_text}});
    require(isRow(result)&&(result.state==="RECORDED_FAILURE_CANDIDATE"||result.state==="IDEMPOTENT")&&result.failure_sha256===expected,"V44_FAILURE_WRITE_READBACK",409);
    const sources=await rpc("lf_saly_visual_failure_sources_v1",{p_order_id:order});
    require(isRow(sources)&&sources.order_id===order&&Array.isArray(sources.failures)&&sources.failures.some(x=>isRow(x)&&x.sha256===expected&&isRow(x.payload)&&x.payload.order_id===order&&x.payload.workflow_run_id===fact.workflow_run_id&&x.payload.workflow_run_attempt===fact.workflow_run_attempt),"V44_FAILURE_PERSISTENCE_READBACK",409);
    return {record:result,verified:true,failure_sha256:expected};
  }
  throw new GatewayError("V44_ACTION_NOT_ALLOWED",400);
}
