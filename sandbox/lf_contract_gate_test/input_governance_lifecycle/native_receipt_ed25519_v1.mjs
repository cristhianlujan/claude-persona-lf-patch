/**
 * Verifies Ed25519 compact-JWS against a configured public key ring.
 * Neither this signature nor a caller-supplied payload proves a vendor call.
 * Fail closed until a trusted issuer actually validates vendor provenance.
 */
const SHA=/^[0-9a-f]{64}$/;
function deny(code){return Object.freeze({status:"BLOCKED",code,signature_valid:false,
  vendor_model_provenance_verified:false,effect_authority:false});}
function raw(s){if(typeof s!=="string"||!s||!/^[A-Za-z0-9_-]+$/.test(s))throw Error("B64URL_INVALID");
  const b=atob(s.replace(/-/g,"+").replace(/_/g,"/")+"=".repeat((4-s.length%4)%4));
  return Uint8Array.from(b,c=>c.charCodeAt(0));}
function obj(v){return v&&typeof v==="object"&&!Array.isArray(v);}
function decode(s){return JSON.parse(new TextDecoder("utf-8",{fatal:true}).decode(raw(s)));}
// Trusted-host input only. The independently authenticated vendor assertion
// is optional; the contract does not imply that a vendor supplies this format.
// Never generate a vendor token here or trust a callback's boolean.
function same(a,b){
  if(a===b)return true;
  if(!obj(a)||!obj(b))return Array.isArray(a)&&Array.isArray(b)&&
    a.length===b.length&&a.every((x,i)=>same(x,b[i]));
  const ka=Object.keys(a).sort(),kb=Object.keys(b).sort();
  return ka.length===kb.length&&ka.every((k,i)=>k===kb[i]&&same(a[k],b[k]));
}
const nonempty=v=>typeof v==="string"&&v.trim().length>0;
async function independentProviderReadback(payload,expected,trust){
  const proof=trust.native_provider_readback;
  const ctx=trust.native_dispatch_readback;
  const transport=trust.native_transport_identity;
  if(!obj(proof)||!obj(proof.trust)||!obj(ctx)||!obj(transport))return null;
  const vt=proof.trust;
  // An attester must not sign its own independent provider assertion.
  if(vt.provider!==expected.executor_provider||vt.issuer===trust.issuer||
     !Array.isArray(vt.keys)||!vt.keys.length||!vt.keys.every(obj)||
     vt.keys.some(k=>trust.keys.some(a=>a.x===k.x))||
     transport.source!=="SERVER_VERIFIED_GITHUB_OIDC"||
     !nonempty(transport.repository)||!/^\d+$/.test(String(transport.workflow_run_id||""))||
     ctx.source!=="SUPABASE_DISPATCH_READBACK"||ctx.verified!==true||
     !obj(ctx.issuer_dispatch)||!obj(ctx.occurrence))return null;
  const occurrence=ctx.occurrence,ds=ctx.issuer_dispatch;
  const scope=ds.dispatch_scope?.native_provider_attestation;
  if(!obj(scope)||!same(scope.occurrence,occurrence)||
     occurrence.schema_version!=="LF_HARNESS_OCCURRENCE_BINDING_V1"||
     occurrence.execution_id!==expected.execution_id||occurrence.harness_action!==expected.phase||
     occurrence.authority_receipt_ref!==("github-oidc://"+transport.repository+"/actions/runs/"+transport.workflow_run_id)||
     !SHA.test(occurrence.request_sha256||"")||!SHA.test(occurrence.operation_revision_sha256||"")||
     !SHA.test(ds.receipt_sha256||"")||!nonempty(ds.orchestrator_execution_id)||
     ds.issued_by_execution_id!==ds.orchestrator_execution_id||
     !nonempty(ds.consumer_execution_id)||ds.consumer_execution_id===expected.execution_id||
     !SHA.test(ds.plan_digest||"")||!SHA.test(scope.issuer_contract_sha256||"")||
     !SHA.test(ctx.prepared_receipt_sha256||"")||!SHA.test(ctx.dispatch_receipt_sha256||"")||
     !SHA.test(ctx.owner_lane_sha256||"")||
     !Number.isSafeInteger(ctx.lease_fence)||ctx.lease_fence<=0||
     !Number.isSafeInteger(ctx.lease_expires_unix)||ctx.lease_expires_unix<=trust.now_unix||
     !nonempty(expected.executor_mode))return null;
  // Reuse the exact Ed25519 verification with a separate pinned provider
  // trust root. No nested trust/readback is passed to the recursive call.
  const sig=await verifyNativeReceiptEd25519V1(proof.jws,expected,{
    now_unix:trust.now_unix,issuer:vt.issuer,audience:vt.audience,keys:vt.keys
  });
  if(sig.signature_valid!==true)return null;
  let vendor;
  try{vendor=decode(proof.jws.split(".")[1]);}catch{return null;}
  const required={
    occurrence,issuer_contract_sha256:scope.issuer_contract_sha256,
    issuer_execution_id:ds.consumer_execution_id,
    consumer_execution_id:expected.execution_id,executor_mode:expected.executor_mode,
    executor_provider:expected.executor_provider,prepared_receipt_sha256:ctx.prepared_receipt_sha256,
    dispatch_receipt_sha256:ctx.dispatch_receipt_sha256,issuer_dispatch_sha256:ds.receipt_sha256,
    owner_lane_sha256:ctx.owner_lane_sha256,lease_fence:ctx.lease_fence,
    provider_response_id:payload.provider_response_id
  };
  for(const [k,value] of Object.entries(required)){
    if(!same(payload[k],value)||!same(vendor[k],value))return null;
  }
  for(const k of ["model","adapter","session_sha256","provider_receipt_ref",
                   "native_session_current","native_remote_fallback_used"]){
    if(!same(payload[k],vendor[k]))return null;
  }
  if(!nonempty(vendor.model)||!nonempty(vendor.adapter)||
     !SHA.test(vendor.session_sha256||"")||!nonempty(vendor.provider_receipt_ref)||
     typeof vendor.native_session_current!=="boolean"||
     typeof vendor.native_remote_fallback_used!=="boolean"||
     (expected.provider_receipt_ref!==undefined&&vendor.provider_receipt_ref!==expected.provider_receipt_ref))return null;
  return Object.freeze({
    native_provenance_valid:true,
    native_session_current:vendor.native_session_current,
    native_remote_fallback_used:vendor.native_remote_fallback_used
  });
}
export async function verifyNativeReceiptEd25519V1(jws,expected,trust){
  if(!obj(expected)||!obj(trust)||!Number.isSafeInteger(trust.now_unix)||
    typeof trust.issuer!=="string"||typeof trust.audience!=="string"||
    !Array.isArray(trust.keys)||!trust.keys.length||!trust.keys.every(obj))
    return deny("NATIVE_RECEIPT_TRUST_CONFIG_MISSING");
  if(typeof jws!=="string"||jws.length>18000)return deny("NATIVE_RECEIPT_JWS_MISSING");
  const parts=jws.split(".");if(parts.length!==3)return deny("NATIVE_RECEIPT_JWS_MALFORMED");
  let head,payload,sig;
  try{head=decode(parts[0]);payload=decode(parts[1]);sig=raw(parts[2]);}
  catch{return deny("NATIVE_RECEIPT_JWS_MALFORMED");}
  if(!obj(head)||!obj(payload)||
    Object.keys(head).sort().join(",")!=="alg,kid,typ"||
    head.alg!=="EdDSA"||head.typ!=="JWT"||
    typeof head.kid!=="string"||!head.kid||sig.byteLength!==64)
    return deny("NATIVE_RECEIPT_ALGORITHM_OR_HEADER_FORBIDDEN");
  const key=trust.keys.find(k=>k.kid===head.kid);
  if(!key||trust.keys.filter(k=>k.kid===head.kid).length!==1||
    key.kty!=="OKP"||key.crv!=="Ed25519"||typeof key.x!=="string"||
    "d" in key)return deny("NATIVE_RECEIPT_TRUSTED_PUBLIC_KEY_MISSING");
  let valid=false;
  try{
    const k=await crypto.subtle.importKey("jwk",{kty:"OKP",crv:"Ed25519",x:key.x,
      ext:true,key_ops:["verify"]},{name:"Ed25519"},false,["verify"]);
    valid=await crypto.subtle.verify("Ed25519",k,sig,
      new TextEncoder().encode(parts[0]+"."+parts[1]));
  }catch{return deny("NATIVE_RECEIPT_SIGNATURE_INVALID");}
  if(!valid)return deny("NATIVE_RECEIPT_SIGNATURE_INVALID");
  if(payload.iss!==trust.issuer||payload.aud!==trust.audience||
     !Number.isSafeInteger(payload.iat)||!Number.isSafeInteger(payload.exp)||
     payload.iat>trust.now_unix+30||payload.exp<=trust.now_unix||
     payload.exp-payload.iat>600||payload.exp<=payload.iat)
     return deny("NATIVE_RECEIPT_ISSUER_AUDIENCE_OR_TIME_INVALID");
  if(payload.schema_version!=="LF_NATIVE_PROVIDER_ATTESTATION_V1"||
     payload.execution_id!==expected.execution_id||
     payload.phase!==expected.phase||
     payload.provider!==expected.executor_provider||
     payload.nonce!==expected.nonce||
     typeof payload.jti!=="string"||payload.jti.length<20||
     typeof payload.provider_response_id!=="string"||
     payload.provider_response_id.length<10)
     return deny("NATIVE_RECEIPT_RUN_PHASE_PROVIDER_BINDING_INVALID");
  if(expected.phase==="STEP70"&&(
     !SHA.test(expected.candidate_sha256||"")||
     !SHA.test(expected.scope_packet_sha256||"")||
     payload.candidate_sha256!==expected.candidate_sha256||
     payload.scope_packet_sha256!==expected.scope_packet_sha256||
     payload.model_call_count!==1||
     payload.producer_subject===payload.reviewer_subject||
     !payload.producer_subject||!payload.reviewer_subject))
     return deny("NATIVE_RECEIPT_STEP70_SCOPE_INDEPENDENCE_INVALID");
  // A local attester signature alone still never suffices. The only
  // positive path requires a separate provider key and exact live dispatch.
  const facts=await independentProviderReadback(payload,expected,trust);
  if(facts)return Object.freeze({status:"NATIVE_PROVIDER_EVIDENCE_VERIFIED",
    signature_valid:true,vendor_model_provenance_verified:true,
    effect_authority:false,jti:payload.jti,provider_response_id:payload.provider_response_id,facts});
  return Object.freeze({status:"ATTESTER_SIGNATURE_VALID_VENDOR_UNPROVEN",
    code:"NATIVE_RECEIPT_EXTERNAL_PROVIDER_EVIDENCE_REQUIRED",
    signature_valid:true,vendor_model_provenance_verified:false,
    effect_authority:false,jti:payload.jti,
    provider_response_id:payload.provider_response_id});
}
