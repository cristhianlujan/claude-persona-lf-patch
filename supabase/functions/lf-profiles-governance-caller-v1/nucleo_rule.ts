// R-P2: invoked only after the existing caller has verified GitHub OIDC.
import { requestSha256 } from "./harness_lifecycle.ts";
type P=Record<string,unknown>;
type Reply=(body:P,status?:number)=>Response;
export const NUCLEO_RULE_ACTION="nucleo_rule_governed_v1";
function canonical(v:unknown):string {
 if(Array.isArray(v))return "["+v.map(canonical).join(",")+"]";
 if(v&&typeof v==="object")return "{"+Object.keys(v as P).sort().map(k=>JSON.stringify(k)+":"+canonical((v as P)[k])).join(",")+"}";
 return JSON.stringify(v);
}
export async function handleNucleoRule(body:P,token:string,rpc:(args:P)=>Promise<P>,respond:Reply):Promise<Response>{
 const fails:P[]=[];const fail=(domain:string,code:string,action:string)=>fails.push({domain,code,action});
 const request=body.request as P;
 if(Object.keys(body).some(k=>!["action","request"].includes(k))||body.action!==NUCLEO_RULE_ACTION)
  fail("envelope","NUCLEO_EDGE_ENVELOPE_INVALID","Enviar solo action y request.");
 if(!request||typeof request!=="object"||Array.isArray(request))fail("request","NUCLEO_EDGE_REQUEST_INVALID","Enviar el objeto Issue exacto.");
 if(!token)fail("authority","NUCLEO_EDGE_OIDC_REQUIRED","Usar el workflow OIDC autorizado.");
 let preimage="";
 if(request&&typeof request==="object"&&!Array.isArray(request)){
  preimage=canonical(request);
  if(new TextEncoder().encode(preimage).length>65536)fail("budget","NUCLEO_EDGE_REQUEST_TOO_LARGE","Reducir el material a 65536 bytes.");
 }
 if(fails.length)return respond({outcome:"BLOCKED",code:"NUCLEO_EDGE_ADMISSION_FAILED",action:"Corregir todos los fallos.",validation_report:{verdict:"FAIL",failures:fails,failure_count:fails.length}},400);
 try {
  const result=await rpc({p_request:request,p_request_preimage:preimage,p_request_sha256:await requestSha256(request),p_oidc_token:token});
  return respond(result,result.outcome==="OK"?200:409);
 } catch {return respond({outcome:"BLOCKED",code:"NUCLEO_EDGE_RPC_FAILED",action:"Verificar el recibo del run y reconciliar antes de reintentar."},502);}
}
