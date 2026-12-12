// Same canonical vectors already exercised by Python and PG17.
import {requestSha256,handleHarnessLifecycle} from "../../../supabase/functions/lf-profiles-governance-caller-v1/harness_lifecycle.ts";
const vectors=JSON.parse(Deno.readTextFileSync(new URL("./lf_jcs_vectors_v1.json",import.meta.url))).vectors;
const sha=async(s:string)=>Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(s)))).map(x=>x.toString(16).padStart(2,"0")).join("");
Deno.test("native transport uses the same JCS vectors",async()=>{
  for(const v of vectors){
    let actual:string|undefined;
    try { actual=await requestSha256(JSON.parse(v.input)); }
    catch(e){if(!v.error)throw e;}
    if(v.error){if(actual!==undefined)throw Error("invalid accepted: "+v.name);}
    else if(actual!==await sha(v.expected))throw Error("canonical digest mismatch: "+v.name);
  }
  console.log("LF_HARNESS_C1_JCS_TRANSPORT_PASS "+vectors.length+"/"+vectors.length);
});
Deno.test("invalid identity cannot reach transition RPC",async()=>{
  for(const value of [JSON.parse('"\\ud800"'),JSON.parse('{"\\udfff":1}'),Infinity,undefined]){
    let failed=false;
    try {await requestSha256({value});} catch {failed=true;}
    if(!failed)throw Error("invalid value hashed");
  }
  let calls=0;
  const response=await handleHarnessLifecycle({op:"transition_decide",execution_id:"EXEC-FIXTURE",step_id:"compose",event:"PRODUCE",facts:{value:JSON.parse('"\\ud800"')}},
    async()=>{calls++;return {result:{}};},{repository:"fixture/repo",run_id:"1"},
    (body,status=200)=>new Response(JSON.stringify(body),{status}));
  if(response.status!==400||calls!==0||(await response.json()).code!=="HARNESS_LIFECYCLE_REQUEST_CANONICAL_INVALID")throw Error("invalid request reached RPC");
});