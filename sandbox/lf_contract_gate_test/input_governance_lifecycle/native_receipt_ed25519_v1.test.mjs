import test from "node:test";
import assert from "node:assert/strict";
import {webcrypto} from "node:crypto";
import {verifyNativeReceiptEd25519V1} from "./native_receipt_ed25519_v1.mjs";

const c=globalThis.crypto??webcrypto;
const b64=s=>Buffer.from(s).toString("base64url");
const toBytes=v=>new TextEncoder().encode(JSON.stringify(v));
const now=1770000000;
const req={
  execution_id:"EXEC-PROFILE-GATE2-1234567890ABCDEF",
  phase:"STEP70",executor_provider:"OPENAI_CHATGPT_NATIVE",
  nonce:"server-issued-nonce-128-bits",
  candidate_sha256:"a".repeat(64),scope_packet_sha256:"b".repeat(64)
};
const claim={
  schema_version:"LF_NATIVE_PROVIDER_ATTESTATION_V1",
  iss:"https://receipt-issuer.invalid/attester",aud:"lf-native-receipt",
  execution_id:req.execution_id,phase:"STEP70",
  provider:req.executor_provider,nonce:req.nonce,
  candidate_sha256:req.candidate_sha256,
  scope_packet_sha256:req.scope_packet_sha256,
  producer_subject:"producer-native",
  reviewer_subject:"reviewer-independent",
  provider_response_id:"resp-for-unit-test-only",
  model_call_count:1,
  jti:"ed25519-fixture-jti-00000000001",
  iat:now-20,exp:now+200
};
let pair,jwk,trust;
async function jws(payload=claim,header={alg:"EdDSA",typ:"JWT",kid:"ephemeral-unit-key"}){
  const h=b64(toBytes(header)),p=b64(toBytes(payload));
  const sig=await c.subtle.sign("Ed25519",pair.privateKey,new TextEncoder().encode(h+"."+p));
  return h+"."+p+"."+b64(new Uint8Array(sig));
}
async function init(){
  pair=await c.subtle.generateKey({name:"Ed25519"},true,["sign","verify"]);
  jwk=await c.subtle.exportKey("jwk",pair.publicKey);
  trust={now_unix:now,issuer:claim.iss,audience:claim.aud,
    keys:[{kid:"ephemeral-unit-key",kty:"OKP",crv:"Ed25519",x:jwk.x}]};
}
await init();
test("ephemeral Ed25519 signature cryptographically verifies but NEVER proves vendor invocation",async()=>{
  const r=await verifyNativeReceiptEd25519V1(await jws(),req,trust);
  assert.equal(r.status,"ATTESTER_SIGNATURE_VALID_VENDOR_UNPROVEN");
  assert.equal(r.signature_valid,true);
  assert.equal(r.vendor_model_provenance_verified,false);
  assert.equal(r.effect_authority,false);
});
test("no JWS blocks",async()=>{
  assert.equal((await verifyNativeReceiptEd25519V1("",req,trust)).status,"BLOCKED");
});
test("tampered signed payload blocks",async()=>{
  const token=await jws();
  const [h,p,s]=token.split(".");
  const tampered=b64(toBytes({...claim,candidate_sha256:"f".repeat(64)}));
  const r=await verifyNativeReceiptEd25519V1(h+"."+tampered+"."+s,req,trust);
  assert.equal(r.code,"NATIVE_RECEIPT_SIGNATURE_INVALID");
});
test("untrusted signing key blocks",async()=>{
  const r=await verifyNativeReceiptEd25519V1(await jws(),req,{...trust,keys:[]});
  assert.equal(r.status,"BLOCKED");
});
test("HS256 algorithm confusion blocks even with signature",async()=>{
  const x=await jws(claim,{alg:"HS256",typ:"JWT",kid:"ephemeral-unit-key"});
  const r=await verifyNativeReceiptEd25519V1(x,req,trust);
  assert.equal(r.code,"NATIVE_RECEIPT_ALGORITHM_OR_HEADER_FORBIDDEN");
});
test("mismatched candidate sha256 blocks",async()=>{
  const r=await verifyNativeReceiptEd25519V1(await jws({...claim,candidate_sha256:"d".repeat(64)}),req,trust);
  assert.equal(r.code,"NATIVE_RECEIPT_STEP70_SCOPE_INDEPENDENCE_INVALID");
});
test("same producer and reviewer blocks",async()=>{
  const r=await verifyNativeReceiptEd25519V1(await jws({...claim,reviewer_subject:"producer-native"}),req,trust);
  assert.equal(r.code,"NATIVE_RECEIPT_STEP70_SCOPE_INDEPENDENCE_INVALID");
});
test("zero model calls blocks Step70",async()=>{
  const r=await verifyNativeReceiptEd25519V1(await jws({...claim,model_call_count:0}),req,trust);
  assert.equal(r.code,"NATIVE_RECEIPT_STEP70_SCOPE_INDEPENDENCE_INVALID");
});
test("expired signed receipt blocks",async()=>{
  const r=await verifyNativeReceiptEd25519V1(await jws({...claim,exp:now-1}),req,trust);
  assert.equal(r.code,"NATIVE_RECEIPT_ISSUER_AUDIENCE_OR_TIME_INVALID");
});
test("wrong issuer blocks",async()=>{
  const r=await verifyNativeReceiptEd25519V1(await jws({...claim,iss:"https://other.invalid"}),req,trust);
  assert.equal(r.code,"NATIVE_RECEIPT_ISSUER_AUDIENCE_OR_TIME_INVALID");
});
test("wrong server-bound nonce blocks",async()=>{
  const r=await verifyNativeReceiptEd25519V1(await jws(),{...req,nonce:"wrong-server-nonce"},trust);
  assert.equal(r.code,"NATIVE_RECEIPT_RUN_PHASE_PROVIDER_BINDING_INVALID");
});
test("RUN signature is still only an attester claim, never RUN start",async()=>{
  const x={...req,phase:"RUN"};
  const r=await verifyNativeReceiptEd25519V1(await jws({...claim,phase:"RUN"}),x,trust);
  assert.equal(r.status,"ATTESTER_SIGNATURE_VALID_VENDOR_UNPROVEN");
  assert.equal(r.effect_authority,false);
});

 // Isolated cryptographic qualification only. The second ephemeral key
 // stands in for a provider-owned trust root; no vendor or runtime is invoked.
test("independent signed provider proof emits exact facts only for current dispatch",async()=>{
  const providerPair=await c.subtle.generateKey({name:"Ed25519"},true,["sign","verify"]);
  const providerKey=await c.subtle.exportKey("jwk",providerPair.publicKey);
  const sha=async x=>Buffer.from(await c.subtle.digest("SHA-256",toBytes(x))).toString("hex");
  const id=c.randomUUID();
  const op="OP_TEST_"+id,issuerExecution="ISSUER_"+id,orchestrator="ORCH_"+id;
  const transport={source:"SERVER_VERIFIED_GITHUB_OIDC",repository:"fixture/"+id,
    workflow_run_id:String(Date.now())};
  const occurrence={schema_version:"LF_HARNESS_OCCURRENCE_BINDING_V1",execution_id:req.execution_id,
    harness_action:req.phase,operation_code:op,request_sha256:await sha("request"+id),
    operation_revision_sha256:await sha("revision"+id),
    authority_receipt_ref:"github-oidc://"+transport.repository+"/actions/runs/"+transport.workflow_run_id};
  const binding={occurrence,issuer_contract_sha256:await sha("contract"+id),
    issuer_execution_id:issuerExecution,consumer_execution_id:req.execution_id,
    executor_mode:"GPT_NATIVE",executor_provider:req.executor_provider,
    prepared_receipt_sha256:await sha("prepared"+id),dispatch_receipt_sha256:await sha("dispatch"+id),
    issuer_dispatch_sha256:await sha("issuer dispatch"+id),owner_lane_sha256:await sha("owner"+id),
    lease_fence:1,provider_response_id:claim.provider_response_id,model:"fixture-model",adapter:"fixture-adapter",
    session_sha256:await sha("session"+id),provider_receipt_ref:"fixture://"+id,
    native_session_current:true,native_remote_fallback_used:false};
  const attester={...claim,...binding};
  const vendor={...attester,iss:"https://provider-fixture.invalid/"+id,aud:"lf-native-provider-fixture"};
  async function vendorToken(value){
    const h=b64(toBytes({alg:"EdDSA",typ:"JWT",kid:"provider-fixture"})),p=b64(toBytes(value));
    const sig=await c.subtle.sign("Ed25519",providerPair.privateKey,new TextEncoder().encode(h+"."+p));
    return h+"."+p+"."+b64(new Uint8Array(sig));
  }
  const providerTrust={provider:req.executor_provider,issuer:vendor.iss,audience:vendor.aud,
    keys:[{kid:"provider-fixture",kty:"OKP",crv:"Ed25519",x:providerKey.x}]};
  const ctx={source:"SUPABASE_DISPATCH_READBACK",verified:true,occurrence,
    prepared_receipt_sha256:binding.prepared_receipt_sha256,dispatch_receipt_sha256:binding.dispatch_receipt_sha256,
    owner_lane_sha256:binding.owner_lane_sha256,lease_fence:binding.lease_fence,lease_expires_unix:now+100,
    issuer_dispatch:{receipt_sha256:binding.issuer_dispatch_sha256,orchestrator_execution_id:orchestrator,
      issued_by_execution_id:orchestrator,consumer_execution_id:issuerExecution,plan_digest:await sha("plan"+id),
      dispatch_scope:{native_provider_attestation:{occurrence,issuer_contract_sha256:binding.issuer_contract_sha256}}}};
  const readback={...trust,native_provider_readback:{trust:providerTrust,jws:await vendorToken(vendor)},
    native_dispatch_readback:ctx,native_transport_identity:transport};
  const expected={...req,executor_mode:binding.executor_mode,provider_receipt_ref:binding.provider_receipt_ref};
  const token=await jws(attester);
  const good=await verifyNativeReceiptEd25519V1(token,expected,readback);
  assert.equal(good.vendor_model_provenance_verified,true);
  assert.deepEqual(good.facts,{native_provenance_valid:true,native_session_current:true,native_remote_fallback_used:false});
  assert.equal(good.effect_authority,false);
  for(const bad of [
    {...readback,native_provider_readback:undefined},
    {...readback,native_transport_identity:{...transport,repository:"foreign"}},
    {...readback,native_dispatch_readback:{...ctx,lease_expires_unix:now}},
    {...readback,native_dispatch_readback:{...ctx,prepared_receipt_sha256:await sha("other")}},
    {...readback,native_dispatch_readback:{...ctx,verified:false}},
    {...readback,native_provider_readback:{trust:{...providerTrust,keys:trust.keys},jws:await vendorToken(vendor)}},
    {...readback,native_provider_readback:{trust:providerTrust,jws:await vendorToken({...vendor,native_session_current:false})}},
    {...readback,native_provider_readback:{trust:providerTrust,jws:await vendorToken({...vendor,provider_response_id:"different-response"})}}
  ]){
    const negative=await verifyNativeReceiptEd25519V1(token,expected,bad);
    assert.equal(negative.vendor_model_provenance_verified,false);
    assert.equal(negative.facts,undefined);
  }
  const observed={...attester,native_session_current:false,native_remote_fallback_used:true};
  const negativeFacts=await verifyNativeReceiptEd25519V1(await jws(observed),expected,
    {...readback,native_provider_readback:{trust:providerTrust,jws:await vendorToken({...vendor,
      native_session_current:false,native_remote_fallback_used:true})}});
  assert.equal(negativeFacts.vendor_model_provenance_verified,true);
  assert.equal(negativeFacts.facts.native_session_current,false);
  assert.equal(negativeFacts.facts.native_remote_fallback_used,true);
});
