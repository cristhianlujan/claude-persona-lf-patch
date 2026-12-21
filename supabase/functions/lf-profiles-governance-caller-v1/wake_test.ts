import { wake } from "./wake.ts";
import { createHmac, generateKeyPairSync } from "node:crypto";

Deno.test("wake rejects unsigned calls, narrows token and binds both governed requests",async()=>{
  const secret="a".repeat(64);
  const values:Record<string,string>={LF_HARNESS_WAKE_SECRET:secret,LF_HARNESS_WAKE_APP_ID:"42",
    LF_HARNESS_WAKE_APP_PRIVATE_KEY:generateKeyPairSync("rsa",{modulusLength:2048}).privateKey.export({type:"pkcs1",format:"pem"}).toString(),
    SUPABASE_URL:"https://test.invalid",SUPABASE_SERVICE_ROLE_KEY:"test"};
  const env=(n:string)=>values[n];
  const errors:string[]=[];
  for (const kind of ["INVALID","EMPTY","REPAIR","RESUME"]) {
    let calls=0;
    const id="EXEC-PROFILE-GATE2-"+"A".repeat(24);
    const label="lf-profile-resume-governed";
    const send:typeof fetch=async(url,opt)=>{
      calls++;
      const body=JSON.parse(String(opt?.body??"{}"));
      if (String(url).endsWith("/installation")) return Response.json({id:17});
      if (String(url).endsWith("/access_tokens")) {
        if (JSON.stringify(body.permissions)!=='{"issues":"write"}'||body.repositories.join()!=="claude-persona-lf-patch") errors.push("token");
        return Response.json({token:"mock"});
      }
      if (String(url).endsWith("/lf_native_wake_take_v1")) return Response.json(kind==="EMPTY"?null:
        {kind,execution_id:id,step_id:"context_admission",source:"b".repeat(64)});
      const issue=JSON.parse(body.body);
      if (!String(url).endsWith("/issues")||body.labels.join()!==label||issue.execution_id!==id||
        (kind==="RESUME"?issue.schema_version!=="LF_PROFILE_NATIVE_RESUME_REQUEST_V1":issue.op!=="recorded_step_repair_claim")) errors.push(kind);
      return Response.json({number:1,labels:[{name:label}]});
    };
    const r=await wake(new Request("https://test.invalid/wake",{method:"POST",headers:{"x-lf-tick":"1",
      "x-lf-wake":createHmac("sha256",secret).update(kind==="INVALID"?"LF_WAKE_V1:2":"LF_WAKE_V1:1").digest("hex")}}),env,send);
    if (kind==="INVALID"?r.status!==403||calls!==0:kind==="EMPTY"?r.status!==204||calls!==3:r.status!==200||calls!==4) errors.push(kind);
  }
  if (errors.length) throw Error(errors.join(","));
});
