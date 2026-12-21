import { createPrivateKey, sign, createHmac, timingSafeEqual } from "node:crypto";
import { Buffer } from "node:buffer";

type Env = (name: string) => string | undefined;
const repo = "cristhianlujan/claude-persona-lf-patch";
const root = "https://api.github.com";
const json = (value: unknown) => Buffer.from(JSON.stringify(value)).toString("base64url");

export async function wake(req: Request, env: Env, send: typeof fetch) {
  const secret = env("LF_HARNESS_WAKE_SECRET") ?? "";
  const tick = req.headers.get("x-lf-tick") ?? "";
  const mac = req.headers.get("x-lf-wake") ?? "";
  if (req.method !== "POST" || !/^[1-9][0-9]{0,17}$/.test(tick) ||
      !/^[a-f0-9]{64}$/.test(secret) || !/^[a-f0-9]{64}$/.test(mac) ||
      !timingSafeEqual(Buffer.from(mac,"hex"),createHmac("sha256",secret).update("LF_WAKE_V1:"+tick).digest())) {
    return new Response(null,{status:403});
  }
  try {
    const app = env("LF_HARNESS_WAKE_APP_ID") ?? "";
    const key = env("LF_HARNESS_WAKE_APP_PRIVATE_KEY");
    const service = env("SUPABASE_SERVICE_ROLE_KEY");
    const url = env("SUPABASE_URL");
    if (!key || !service || !url || !/^[1-9][0-9]*$/.test(app)) throw Error();
    const now = Math.floor(Date.now()/1000);
    const input = json({alg:"RS256",typ:"JWT"})+"."+json({iat:now-30,exp:now+300,iss:app});
    const jwt = input+"."+sign("RSA-SHA256",Buffer.from(input),createPrivateKey(key)).toString("base64url");
    async function api(path:string, bearer:string, body?:unknown) {
      const r = await send(root+path,{method:body?"POST":"GET",redirect:"error",
        headers:{authorization:"Bearer "+bearer,"user-agent":"lf-harness-wake","content-type":"application/json"},
        body:JSON.stringify(body),signal:AbortSignal.timeout(5000)});
      if (!r.ok) throw Error();
      return await r.json();
    }
    const {id} = await api("/repos/"+repo+"/installation",jwt);
    if (!Number.isSafeInteger(id) || id<=0) throw Error();
    const {token} = await api("/app/installations/"+id+"/access_tokens",jwt,
      {repositories:[repo.split("/")[1]],permissions:{issues:"write"}});
    if (!token) throw Error();
    const rpc = await send(url+"/rest/v1/rpc/lf_native_wake_take_v1",{method:"POST",redirect:"error",
      headers:{authorization:"Bearer "+service,apikey:service,"content-type":"application/json"},
      body:JSON.stringify({p_tick:tick}),signal:AbortSignal.timeout(5000)});
    if (!rpc.ok) throw Error();
    const job = await rpc.json();
    if (!job) return new Response(null,{status:204});
    if (!/^EXEC-PROFILE-GATE2-[0-9A-F]{24}$/.test(job.execution_id) ||
        !["RESUME","REPAIR"].includes(job.kind)) throw Error();
    const body = job.kind==="RESUME"
      ? {schema_version:"LF_PROFILE_NATIVE_RESUME_REQUEST_V1",execution_id:job.execution_id}
      : {schema_version:"LF_HARNESS_LIFECYCLE_REQUEST_V1",op:"recorded_step_repair_claim",
         execution_id:job.execution_id,step_id:job.step_id,source_receipt_sha256:job.source};
    const label = "lf-profile-resume-governed";
    const issue = await api("/repos/"+repo+"/issues",token,{
      title:"Harness · "+job.kind+" · "+job.execution_id+" · "+tick,body:JSON.stringify(body),labels:[label]});
    if (!issue.number || !issue.labels?.some((l:{name:string})=>l.name===label)) throw Error();
    return Response.json({issue:issue.number});
  } catch {
    return Response.json({action:"Verify App installation, Issues write and wake configuration before the next tick."},{status:502});
  }
}
