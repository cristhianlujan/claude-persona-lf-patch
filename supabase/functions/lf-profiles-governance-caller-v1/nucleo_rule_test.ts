import {handleNucleoRule,NUCLEO_RULE_ACTION} from "./nucleo_rule.ts";
import {requestSha256} from "./harness_lifecycle.ts";
const respond=(b:Record<string,unknown>,s=200)=>new Response(JSON.stringify(b),{status:s});
Deno.test("Núcleo transport binds exact request and OIDC separately",async()=>{
 const request={schema_version:"LF_NUCLEO_RULE_REQUEST_V1",op:"proponer",regla:"TEST",expected_version:0,expected_hash:null,payload:{codigo:"TEST"}};
 let args:Record<string,unknown>={};
 const r=await handleNucleoRule({action:NUCLEO_RULE_ACTION,request},"verified-fixture",async a=>{args=a;return {outcome:"OK"};},respond);
 if(r.status!==200||args.p_oidc_token!=="verified-fixture"||args.p_request_sha256!==await requestSha256(request)||await requestSha256(JSON.parse(String(args.p_request_preimage)))!==await requestSha256(request))throw Error("binding");
});
Deno.test("Núcleo rejects all independent invalid domains without RPC",async()=>{
 let calls=0;
 const r=await handleNucleoRule({action:"wrong",request:null,authority:"forged"},"",async()=>{calls++;return {};},respond);
 const b=await r.json();if(r.status!==400||calls!==0||b.validation_report.failure_count!==3)throw Error("all FAIL");
});
