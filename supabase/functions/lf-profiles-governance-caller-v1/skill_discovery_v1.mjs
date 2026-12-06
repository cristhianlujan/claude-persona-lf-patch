// Candidate for the existing OIDC Edge: call only with server-read catalog and authenticated runner output. This module does not itself authenticate transport or prove semantic completeness.
function canonical(v){
 if(v===null||typeof v!=="object")return JSON.stringify(v);
 if(Array.isArray(v))return "["+v.map(canonical).join(",")+"]";
 return "{"+Object.keys(v).sort().map(k=>JSON.stringify(k)+":"+canonical(v[k])).join(",")+"}";
}
function requireThat(ok,code){if(!ok)throw Error(code)}
export async function mergeDiscovery(git,catalog,context,digest){
 const arr=Array.isArray, str=v=>typeof v==="string"&&v.trim().length>0, sha40=v=>typeof v==="string"&&/^[a-f0-9]{40}$/.test(v),sha64=v=>typeof v==="string"&&/^[a-f0-9]{64}$/.test(v);
 const eq=(a,b)=>canonical(a)===canonical(b);
 const domains={skills:["skills/"],profiles:["profiles/"],scripts:["scripts/"],services:["services/","supabase/functions/"],migrations:["supabase/migrations/","gobernanza/"],sandbox:["sandbox/","docs/"]};
 const hash=async v=>digest(canonical(v));
 const unique=xs=>new Set(xs).size===xs.length;
 const validPath=p=>str(p)&&!p.startsWith("/")&&!p.split("/").some(x=>!x||x==="."||x==="..")&&!p.includes("\\");
 requireThat(context?.operation_code==="CREACION_SKILL_LF"&&str(context.execution_id)&&sha40(context.revision)&&git?.revision===context.revision,"DISCOVERY_CONTEXT_UNBOUND");
 requireThat(git.semantic_completeness_certified===false&&git.write_authorized===false&&sha64(git.discovery_sha256),"DISCOVERY_UNAUTHORIZED_CLAIM");
 const {discovery_sha256,...raw}=git;
 requireThat(await hash(raw)===discovery_sha256,"DISCOVERY_DIGEST_MISMATCH");
 requireThat(arr(git.capabilities)&&git.capabilities.length>0&&git.capabilities.length<=12&&git.capabilities.every(c=>str(c.id)&&str(c.need)&&arr(c.terms)&&c.terms.length>0&&c.terms.length<=12&&c.terms.every(t=>str(t)&&t.length>=2&&t.length<=100&&t===t.trim()&&!/[\x00-\x1f]/.test(t))&&unique(c.terms.map(t=>t.toLowerCase())))&&unique(git.capabilities.map(c=>c.id)),"DISCOVERY_CAPABILITIES_INVALID");
 requireThat(arr(git.hits)&&git.hits.length<=250&&unique(git.hits.map(h=>h.id))&&arr(git.searches),"DISCOVERY_GIT_PACKET_INVALID");
 const hits=[];
 for(const h of git.hits){
  requireThat(h.source_kind==="GIT_BLOB"&&validPath(h.path)&&sha40(h.blob_sha)&&h.id===await hash({path:h.path,blob:h.blob_sha})&&h.readback_ref===`git:${git.revision}:${h.path}:${h.blob_sha}`,"DISCOVERY_GIT_IDENTITY_INVALID");
  hits.push({...h,state:h.path.startsWith("sandbox/")?"CANDIDATE":"UNKNOWN"});
 }
 const searches=[];
 const seen=new Set();
 for(const s of git.searches){
  const cap=git.capabilities.find(c=>c.id===s.capability_id),key=canonical([s.capability_id,s.domain,s.query]);
  const {receipt_sha256,...entry}=s;
  requireThat(cap&&Object.hasOwn(domains,s.domain)&&cap.terms.includes(s.query)&&!seen.has(key)&&s.revision===git.revision&&s.query_executed_completely===true&&Number.isInteger(s.tree_file_count)&&s.tree_file_count>=0&&arr(s.hit_ids)&&unique(s.hit_ids)&&s.hit_ids.length<=s.tree_file_count&&sha64(receipt_sha256)&&await hash(entry)===receipt_sha256,"DISCOVERY_SEARCH_RECEIPT_INVALID");
  requireThat(s.hit_ids.every(id=>hits.some(h=>h.id===id&&domains[s.domain].some(prefix=>h.path.startsWith(prefix)))),"DISCOVERY_HIT_DOMAIN_MISMATCH");
  seen.add(key);
  searches.push({id:receipt_sha256,capability_id:s.capability_id,domain:s.domain,query:s.query,receipt_ref:`git-query:${receipt_sha256}`,hit_ids:s.hit_ids,complete:true});
 }
 requireThat(git.capabilities.every(c=>c.terms.every(t=>Object.keys(domains).every(d=>seen.has(canonical([c.id,d,t])))))&&hits.every(h=>searches.some(s=>s.hit_ids.includes(h.id))),"DISCOVERY_QUERY_COVERAGE_MISSING");
 // Catalog is a server-read complete relation snapshot, never the request body.
 // A catalog READY state does not prove a runtime invocation.
 requireThat(catalog?.relation==="public.lf_skill_catalog_v1"&&arr(catalog.rows)&&catalog.rows.length<=1000&&Number.isInteger(catalog.total)&&catalog.total===catalog.rows.length&&catalog.rows.every(r=>str(r.skill_code)&&str(r.status)&&str(r.handler_fn))&&unique(catalog.rows.map(r=>r.skill_code)),"DISCOVERY_CATALOG_INCOMPLETE");
 const rows=[...catalog.rows].sort((a,b)=>a.skill_code.localeCompare(b.skill_code,"en"));
 const catalogSha=await hash({relation:catalog.relation,rows});
 const dbHits=[];
 for(const r of rows){
  const rowSha=await hash(r),id=await hash({relation:catalog.relation,code:r.skill_code,row_sha256:rowSha});
  dbHits.push({row:r,hit:{id,source_kind:"DB_ROW",path:`${catalog.relation}/${r.skill_code}`,row_sha256:rowSha,readback_ref:`supabase:${catalog.relation}:${r.skill_code}:${rowSha}`,source_status:r.status,state:r.status==="DRAFT"?"CANDIDATE":"UNKNOWN"}});
 }
 for(const c of git.capabilities)for(const term of c.terms){
  const matched=dbHits.filter(x=>canonical(x.row).toLowerCase().includes(term.toLowerCase())).map(x=>x.hit);
  for(const h of matched)if(!hits.some(x=>x.id===h.id))hits.push(h);
  const hit_ids=matched.map(h=>h.id).sort();
  const receipt=await hash({catalog_sha256:catalogSha,capability_id:c.id,query:term,hit_ids});
  searches.push({id:receipt,capability_id:c.id,domain:"catalog",query:term,receipt_ref:`supabase-query:${receipt}`,hit_ids,complete:true});
 }
 const snapshot={schema_version:"SKILL_DISCOVERY_SNAPSHOT_V1",execution_id:context.execution_id,revision:git.revision,capabilities:git.capabilities,searches,hits,git_discovery_sha256:discovery_sha256,catalog_snapshot_sha256:catalogSha,catalog_row_count:rows.length,semantic_completeness_certified:false,write_authorized:false};
 return {...snapshot,snapshot_sha256:await hash(snapshot)};
}
export async function assessDiscovery(snapshot,assessment,digest,structuralValidator){
 if(!snapshot||!assessment||assessment.snapshot_sha256!==snapshot.snapshot_sha256)return {valid:false,code:"REUSE_SNAPSHOT_UNBOUND"};
 const {snapshot_sha256,...data}=snapshot;
 if(await digest(canonical(data))!==snapshot_sha256)return {valid:false,code:"REUSE_SNAPSHOT_DIGEST_MISMATCH"};
 const result=structuralValidator(snapshot,assessment);
 return result.valid?{...result,snapshot_sha256,assessment_sha256:await digest(canonical(assessment))}:result;
}
export async function sha256Text(s){return Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(s))),b=>b.toString(16).padStart(2,'0')).join('');}

export async function resolveDiscoveryTransport(args,fetchFn,merge,digest){
 const {parentId,childId,identity,repository,receipt,request,config}=args;
 const fail=code=>({ok:false,code});
 const plain=x=>x!==null&&typeof x==="object"&&!Array.isArray(x);
 if(!identity||identity.method!=="GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1"||identity.repository!==repository||identity.workflow_ref!==repository+"/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main"||!/^[1-9][0-9]{4,19}$/.test(identity.run_id)||!/^[a-f0-9]{40}$/.test(identity.workflow_sha))return fail("SKILL_DISCOVERY_OIDC_INVALID");
 if(!plain(receipt)||Object.keys(receipt).sort().join(",")!=="child_execution_id,execution_id,git_packet,run_id,workflow_sha"||receipt.execution_id!==parentId||receipt.child_execution_id!==childId||receipt.run_id!==identity.run_id||receipt.workflow_sha!==identity.workflow_sha||receipt.git_packet?.revision!==identity.workflow_sha)return fail("SKILL_DISCOVERY_RUN_BINDING_INVALID");
 if(!plain(request)||Object.keys(request).join(",")!=="capabilities"||!Array.isArray(request.capabilities)||canonical(receipt.git_packet.capabilities)!==canonical(request.capabilities))return fail("SKILL_DISCOVERY_REQUEST_INVALID");
 if(new TextEncoder().encode(JSON.stringify(receipt)).length>44000)return fail("SKILL_DISCOVERY_WIRE_LIMIT");
 let rows,total;
 try{
  const res=await fetchFn(config.supabaseUrl+"/rest/v1/lf_skill_catalog_v1?select=skill_code,description,required_operation,handler_fn,effect,status&order=skill_code.asc",{method:"GET",headers:{apikey:config.serviceRoleKey,authorization:"Bearer "+config.serviceRoleKey,Prefer:"count=exact",Range:"0-999"},signal:AbortSignal.timeout(15000)});
  if(!res.ok)return fail("SKILL_DISCOVERY_CATALOG_READ_FAILED");
  const range=res.headers.get("content-range")?.match(/^0-(\d+)\/(\d+)$/);
  rows=await res.json();total=range?Number(range[2]):-1;
  if(!Array.isArray(rows)||!range||!Number.isSafeInteger(total)||total<1||total>1000||Number(range[1])!==total-1||rows.length!==total)return fail("SKILL_DISCOVERY_CATALOG_INCOMPLETE");
 }catch{return fail("SKILL_DISCOVERY_CATALOG_READ_FAILED")}
 try{
  const snapshot=await merge(receipt.git_packet,{relation:"public.lf_skill_catalog_v1",rows,total},{operation_code:"CREACION_SKILL_LF",execution_id:childId,revision:identity.workflow_sha},digest);
  const runner_binding={source:"EXISTING_NATIVE_OIDC_RUNNER_AND_EDGE",execution_id:childId,parent_execution_id:parentId,repository,workflow_ref:identity.workflow_ref,workflow_sha:identity.workflow_sha,run_id:identity.run_id,snapshot_sha256:snapshot.snapshot_sha256};
  if(new TextEncoder().encode(JSON.stringify({snapshot,runner_binding})).length>44000)return fail("SKILL_DISCOVERY_SNAPSHOT_LIMIT");
  return {ok:true,snapshot,runner_binding};
 }catch(e){return fail(typeof e?.message==="string"&&/^(DISCOVERY|REUSE)_[A-Z0-9_]+$/.test(e.message)?e.message:"SKILL_DISCOVERY_SNAPSHOT_INVALID")}
}
