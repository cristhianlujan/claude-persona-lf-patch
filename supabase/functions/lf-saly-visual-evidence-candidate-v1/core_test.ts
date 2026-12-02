import { dispatch, GatewayError } from "./core.ts";
function assert(x:unknown){if(!x)throw Error("ASSERT");}
async function rejects(fn:()=>Promise<unknown>,code:string){try{await fn();}catch(e){assert(e instanceof GatewayError&&e.message===code);return;}throw Error("EXPECTED_REJECTION:"+code);}
Deno.test("candidate exact action, scope and field boundary",async()=>{
  let calls=0;
  const forbidden=async()=>{calls++;throw Error("RPC_MUST_NOT_RUN");};
  await rejects(()=>dispatch({action:"RECORD",order_id:28},forbidden),"V44_ACTION_NOT_ALLOWED");
  await rejects(()=>dispatch({action:"KNOWLEDGE",order_id:11,phase:"QA"},forbidden),"V44_ORDER_NOT_AUTHORIZED");
  await rejects(()=>dispatch({action:"KNOWLEDGE",order_id:28,phase:"QA",rpc:"anything"},forbidden),"REQUEST_FIELD_NOT_ALLOWED");
  await rejects(()=>dispatch({action:"KNOWLEDGE",order_id:28,phase:"UNKNOWN"},forbidden),"V44_PHASE_INVALID");
  await rejects(()=>dispatch({action:"FAILURE_RECORD",order_id:28,failure_text:"{"},forbidden),"V44_FAILURE_JSON_INVALID");
  await rejects(()=>dispatch({action:"FAILURE_RECORD",order_id:28,failure_text:JSON.stringify({schema:"VISUAL_OPERATIONAL_FAILURE_V1",kind:"WORKFLOW_FAILURE",order_id:29,cause_status:"UNRESOLVED",spec_sha256:null,creative_attempt:null})},forbidden),"V44_FAILURE_SCOPE");
  assert(calls===0);
});
Deno.test("knowledge exact RPC and result scope",async()=>{
  const result={order_id:28,item_id:32,spec_sha256:"a".repeat(64),knowledge:{schema:"VISUAL_KNOWLEDGE_LOOKUP_V2",business:"SALY",phase:"QA",prevention_candidate_count:1,prevention_candidates:[{rule_id:"fixture"}]}};
  assert(await dispatch({action:"KNOWLEDGE",order_id:28,phase:"QA"},async(fn,args)=>{assert(fn==="lf_saly_visual_knowledge_context_v2"&&args.p_order_id===28&&args.p_phase==="QA"&&args.p_dimensions===null);return result;})===result);
  await rejects(()=>dispatch({action:"KNOWLEDGE",order_id:28,phase:"QA"},async()=>({...result,order_id:29})),"V44_CONTEXT_READBACK");
  await rejects(()=>dispatch({action:"KNOWLEDGE",order_id:28,phase:"QA"},async()=>({...result,knowledge:{...result.knowledge,prevention_candidate_count:0}})),"V44_KNOWLEDGE_READBACK");
});
Deno.test("failure write must have exact durable readback",async()=>{
 const fact={schema:"VISUAL_OPERATIONAL_FAILURE_V1",kind:"WORKFLOW_FAILURE",order_id:28,cause_status:"UNRESOLVED",spec_sha256:null,creative_attempt:null,workflow_run_id:123,workflow_run_attempt:1};
 const failure_text=JSON.stringify(fact);
 const expected=[...new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(failure_text)))].map(b=>b.toString(16).padStart(2,"0")).join("");
 const req={action:"FAILURE_RECORD",order_id:28,failure_text};
 const calls:string[]=[];
 const result=await dispatch(req,async(fn,args)=>{calls.push(fn);if(fn==="lf_saly_visual_failure_record_v1"){assert(JSON.stringify(args.p)===JSON.stringify({order_id:28,failure_text}));return {state:"RECORDED_FAILURE_CANDIDATE",failure_sha256:expected};}return {order_id:28,failures:[{sha256:expected,payload:fact}]};});
 assert((result as Record<string,unknown>).verified===true&&calls.join(",")==="lf_saly_visual_failure_record_v1,lf_saly_visual_failure_sources_v1");
 await rejects(()=>dispatch(req,async(fn)=>fn.endsWith("record_v1")?{state:"IDEMPOTENT",failure_sha256:expected}:{order_id:28,failures:[]}),"V44_FAILURE_PERSISTENCE_READBACK");
 await rejects(()=>dispatch(req,async()=>({state:"IDEMPOTENT",failure_sha256:"f".repeat(64)})),"V44_FAILURE_WRITE_READBACK");
});
