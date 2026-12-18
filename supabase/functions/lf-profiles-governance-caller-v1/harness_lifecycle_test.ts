import {handleHarnessLifecycle,requestSha256} from "./harness_lifecycle.ts";
const respond=(b:Record<string,unknown>,s=200)=>new Response(JSON.stringify(b),{status:s});
const id={repository:"o/r",run_id:"77",workflow_sha:"a"};
function eq(a:unknown,b:unknown,m=""){if(JSON.stringify(a)!==JSON.stringify(b))throw new Error(`${m}: ${JSON.stringify(a)} != ${JSON.stringify(b)}`);}
function mk(){const calls:{name:string,args:Record<string,unknown>}[]=[];
 return {calls,rpc:async(name:string,args:Record<string,unknown>)=>{calls.push({name,args});return {result:{ok:name}};}};}

Deno.test("harness lifecycle transport: ops route to Supabase RPCs only",async()=>{
 const m=mk();
 let r=await handleHarnessLifecycle({op:"dispatch_status"},m.rpc,id,respond);eq(r.status,200);eq(m.calls[0].name,"lf_harness_dispatch_status_v1");
 r=await handleHarnessLifecycle({op:"dispatch_claim",lane:"CLAUDE_NATIVE",owner:"claude:s1"},m.rpc,id,respond);eq(m.calls[1].args,{p_lane:"CLAUDE_NATIVE",p_owner:"claude:s1"});
 r=await handleHarnessLifecycle({op:"owner_declare",execution_id:"EXEC-X",lane:"GPT_NATIVE",owner:"gpt:s1"},m.rpc,id,respond);eq(m.calls[2].name,"lf_execution_owner_declare_v1");
 r=await handleHarnessLifecycle({op:"stage_context",execution_id:"EXEC-X",step_id:"intake",event:"PRODUCE"},m.rpc,id,respond);eq(m.calls[3].args,{p_execution_id:"EXEC-X",p_step_id:"intake",p_event:"PRODUCE"});
 const body={op:"transition_decide",execution_id:"EXEC-X",step_id:"intake",event:"PRODUCE",facts:{f:true},evidence_refs:{f:"github://o/r/issues/1"},
  authority_receipt_ref:"forged://x",request_sha256:"0".repeat(64)};
 r=await handleHarnessLifecycle(body,m.rpc,id,respond);const b=await r.json();eq(b.effect_authority,false);
 const occ=m.calls[4].args.p_occurrence as Record<string,unknown>;
 eq(occ.authority_receipt_ref,"github-oidc://o/r/actions/runs/77","authority from OIDC, not body");eq(occ.request_sha256,await requestSha256(body));
});

Deno.test("harness lifecycle transport: fail closed",async()=>{
 const m=mk();const code=async(b:Record<string,unknown>,i:unknown=id)=>(await (await handleHarnessLifecycle(b,m.rpc,i as typeof id,respond)).json()).code;
 eq(await code({op:"drop"}),"HARNESS_LIFECYCLE_OP_UNSUPPORTED");
 eq(await code({op:"dispatch_status"},{}),"HARNESS_LIFECYCLE_OIDC_IDENTITY_REQUIRED");
 eq(await code({op:"dispatch_claim",lane:"TRAIN",owner:"x:y1"}),"HARNESS_LIFECYCLE_NATIVE_LANE_REQUIRED");
 eq(await code({op:"dispatch_claim",lane:"GPT_NATIVE",owner:"a b"}),"HARNESS_LIFECYCLE_OWNER_INVALID");
 eq(await code({op:"transition_decide",execution_id:"EXEC-X",step_id:"intake"}),"HARNESS_LIFECYCLE_EVENT_INVALID");
 eq(await code({op:"transition_decide",execution_id:"EXEC-X",step_id:"intake",event:"PRODUCE",evidence_refs:{f:"no ref"}}),"HARNESS_LIFECYCLE_EVIDENCE_REF_INVALID");
 eq(await code({op:"stage_context",execution_id:"EXEC-X",step_id:"Bad Step"}),"HARNESS_LIFECYCLE_STEP_ID_INVALID");
 eq(m.calls.length,0);
});

Deno.test("artifact reference reuses authenticated carrier; no material or raw error escapes",async()=>{
 const caller={method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",repository:"o/r",
  workflow_ref:"o/r/.github/workflows/native.yml@refs/heads/main",workflow_sha:"a".repeat(40),run_id:"77"};
 const body={op:"artifact_ref",execution_id:"EXEC-X",artifact_ref:{key:"typed:design:1",sha256:"b".repeat(64)}};
 const calls:unknown[]=[];
 const rpc=async(name:string,args:Record<string,unknown>)=>{calls.push({name,args});return {result:{
  state:"PRESENT",execution_id:"EXEC-X",key:body.artifact_ref.key,sha256:body.artifact_ref.sha256,seq:9,
  material:{content_utf8:"PRIVATE_FIXTURE"},effect_authority:false}};};
 let r=await handleHarnessLifecycle(body,rpc,caller,respond);
 eq(await r.json(),{outcome:"OK",op:"artifact_ref",result:{state:"PRESENT",...body.artifact_ref,seq:9},effect_authority:false});
 eq(calls,[{name:"lf_execution_artifact_carrier_v1",args:{p_execution_id:"EXEC-X",p_caller:caller,p_request:{op:"READ",...body.artifact_ref}}}]);
 r=await handleHarnessLifecycle({...body,material:{}},rpc,caller,respond);eq(r.status,400);
 r=await handleHarnessLifecycle(body,rpc,id,respond);eq(r.status,403);eq(calls.length,1);
 r=await handleHarnessLifecycle(body,async()=>({error:new Response("PRIVATE_FIXTURE",{status:500})}),caller,respond);
 eq(r.status,409);eq((await r.json()).code,"ARTIFACT_REFERENCE_UNAVAILABLE");
 r=await handleHarnessLifecycle(body,async()=>({result:{state:"PRESENT",execution_id:"OTHER",effect_authority:false}}),caller,respond);
 eq(r.status,409);
 r=await handleHarnessLifecycle(body,async()=>({result:{state:"ABSENT",effect_authority:false,material:"PRIVATE_FIXTURE"}}),caller,respond);
 eq(await r.json(),{outcome:"OK",op:"artifact_ref",result:{state:"ABSENT",...body.artifact_ref},effect_authority:false});
});

Deno.test("P5a agent resolution is generic, source-bound and does not claim",async()=>{
 const caller={method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",repository:"o/r",
  workflow_ref:"o/r/.github/workflows/native.yml@refs/heads/main",workflow_sha:"a".repeat(40),run_id:"77"};
 const calls:unknown[]=[];
 const body={op:"agent_resolve",execution_id:"EXEC-X",lane:"new:lane",owner:"owner:01"};
 const resolved={schema_version:"LF_HARNESS_AGENT_RESOLUTION_V1",outcome:"RESOLVED",execution_id:"EXEC-X",lane:"new:lane",
   component:{component_code:"variant_a"},validation_report:{verdict:"PASS"},effect_authority:false};
 const rpc=async(name:string,args:Record<string,unknown>)=>{calls.push({name,args});return {result:resolved};};
 let r=await handleHarnessLifecycle(body,rpc,caller,respond);
 eq(r.status,200);eq(await r.json(),{outcome:"RESOLVED",op:"agent_resolve",result:resolved,effect_authority:false});
 eq(calls,[{name:"lf_harness_agent_resolve_v1",args:{p_execution_id:"EXEC-X",p_lane:"new:lane",p_owner:"owner:01",p_caller:caller}}]);
 r=await handleHarnessLifecycle({...body,p_caller:caller},rpc,caller,respond);eq(r.status,400);
 r=await handleHarnessLifecycle(body,rpc,id,respond);eq(r.status,403);eq(calls.length,1);
 for(const code of ["GOVERNANCE_APPROVAL_AGENT_LANE_MISMATCH","GOVERNANCE_APPROVAL_AGENT_OWNER_MISMATCH"]){
   const failed={...resolved,outcome:"FAIL",component:null,code,action:"Recover exact binding",validation_report:{verdict:"FAIL"}};
   r=await handleHarnessLifecycle(body,async()=>({result:failed}),caller,respond);
   eq(r.status,409);eq(await r.json(),{outcome:"FAIL",op:"agent_resolve",result:failed,effect_authority:false});
 }
 r=await handleHarnessLifecycle(body,async()=>({result:{...resolved,execution_id:"OTHER"}}),caller,respond);eq(r.status,409);
 r=await handleHarnessLifecycle(body,async()=>({error:new Response("PRIVATE_RPC_ERROR",{status:500})}),caller,respond);eq(r.status,409);
 eq((await r.json()).code,"DEPENDENCIES_AGENT_COMPONENT_UNAVAILABLE");
});

Deno.test("D07 exact claim is OIDC-bound; never falls through to general claim",async()=>{
 const caller={method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",repository:"o/r",
  workflow_ref:"o/r/.github/workflows/native.yml@refs/heads/main",workflow_sha:"a".repeat(40),run_id:"77"};
 const body={action:"harness_lifecycle_v1",op:"dispatch_claim_exact",execution_id:"EXEC-X",dispatch_id:7,
  lane:"GPT_NATIVE",owner:"gpt:s1",order_receipt_sha256:"b".repeat(64)};
 const x={schema_version:"LF_D07_EXACT_CLAIM_V1",outcome:"CLAIMED",effect_authority:false,execution_id:"EXEC-X",
  dispatch_id:7,lane:"GPT_NATIVE",owner:"gpt:s1",repair_order_receipt_sha256:body.order_receipt_sha256,allowed_paths:["src/fixture.py"],repair_order:{effect_authority:false}};
 const calls:unknown[]=[];
 const rpc=async(name:string,args:Record<string,unknown>)=>{calls.push({name,args});return {result:x};};
 let r=await handleHarnessLifecycle(body,rpc,caller,respond);
 eq(r.status,200);eq(calls,[{name:"lf_harness_dispatch_claim_exact_v1",args:{p_execution_id:"EXEC-X",p_dispatch_id:7,
  p_lane:"GPT_NATIVE",p_owner:"gpt:s1",p_order_receipt_sha256:body.order_receipt_sha256,p_repository:"o/r"}}]);
 r=await handleHarnessLifecycle(body,rpc,id,respond);eq(r.status,403);
 r=await handleHarnessLifecycle({...body,dispatch_id:0},rpc,caller,respond);eq(r.status,400);
 r=await handleHarnessLifecycle({...body,admitted_recovery:{}},rpc,caller,respond);eq(r.status,400);
 eq(calls.length,1);
 r=await handleHarnessLifecycle(body,async()=>({result:{...x,dispatch_id:8}}),caller,respond);eq(r.status,409);
 r=await handleHarnessLifecycle(body,async()=>({result:{outcome:"BLOCKED",effect_authority:false,
  code:"DISPATCH_EXACT_LEASE_LIVE",action:"Recover lease"}}),caller,respond);eq(r.status,409);
 eq((await r.json()).code,"DISPATCH_EXACT_LEASE_LIVE");
});
