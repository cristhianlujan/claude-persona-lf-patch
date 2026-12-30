// Shared read-only GitHub API transport. The broker v2 and lifecycle server
// reuse the same installation-token reader. No new broker action or permission.
type Fetcher = (input: string | URL | Request, init?: RequestInit) => Promise<Response>;
export async function githubActionsJson(fetchFn: Fetcher, url: string, token?: string, label="GITHUB_AUTH_READBACK",timeoutMs=15000): Promise<any> {
  const parsed=new URL(url);
  if (parsed.origin!=="https://api.github.com" || parsed.username || parsed.password) throw new Error("GITHUB_READBACK_URL_INVALID");
  const headers: Record<string,string> = {accept:"application/vnd.github+json",
    "x-github-api-version":"2022-11-28","user-agent":"lf-p0-exact-head-evidence-broker-v2"};
  if(token) headers.authorization="Bearer "+token;
  const res=await fetchFn(parsed.toString(),{headers,redirect:"error",signal:AbortSignal.timeout(timeoutMs)});
  const raw=await res.text();
  if(!res.ok) throw new Error(label+"_"+res.status);
  return raw?JSON.parse(raw):null;
}
// The membership check is shared by Actions and private contents. Temporary
// credentials from the verified Train App workflow additionally require exact scope.
async function installationRepository(fetchFn: Fetcher, repository: string, token: string, exactScope=false): Promise<any> {
  if (!token) throw new Error("GITHUB_INSTALLATION_TOKEN_UNAVAILABLE");
  for (let page=1;page<=10;page++) {
    const data=await githubActionsJson(fetchFn,"https://api.github.com/installation/repositories?per_page=100&page="+page,token);
    if(!Array.isArray(data?.repositories)) throw new Error("GITHUB_INSTALLATION_REPOSITORY_UNVERIFIED");
    if(exactScope && (data.total_count!==1 || data.repositories.length!==1))
      throw new Error("GITHUB_INSTALLATION_TOKEN_SCOPE_MISMATCH");
    const found=data.repositories.find((x:any)=>x?.full_name===repository);
    if(found) return found;
    if(data.repositories.length<100) break;
  }
  throw new Error("GITHUB_INSTALLATION_REPOSITORY_MISMATCH");
}
export function installationActionsReader(fetchFn: Fetcher, repository: string, token: string) {
  let authorized=false;
  return async (path:string):Promise<any>=>{
    if(!authorized) { await installationRepository(fetchFn,repository,token); authorized=true; }
    if(!/^\/(?:actions\/runs\/|pulls\/)/.test(path))throw new Error("GITHUB_CI_READ_PATH_INVALID");
    return await githubActionsJson(fetchFn,"https://api.github.com/repos/"+repository+path,token,"GITHUB_AUTH_READBACK",5000);
  };
}

export type PrivateNativeRef = {repository:string; repository_id:number; commit:string; sha256:string; kind:"profile_output"|"semantic_judge_review"};
export function privateNativeRef(value:unknown): PrivateNativeRef|null {
  if (!value || typeof value!=="object" || Array.isArray(value)) return null;
  const r=value as PrivateNativeRef;
  if(Object.keys(r).sort().join("|")!=="commit|kind|repository|repository_id|sha256" ||
     typeof r.repository!=="string" || !/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(r.repository) ||
     r.repository.split("/").some(x=>x==="."||x==="..") ||
     !Number.isSafeInteger(r.repository_id) || r.repository_id<=0 ||
     typeof r.commit!=="string" || !/^[0-9a-f]{40}$/.test(r.commit) ||
     typeof r.sha256!=="string" || !/^[0-9a-f]{64}$/.test(r.sha256) ||
     !["profile_output","semantic_judge_review"].includes(r.kind)) return null;
  return r;
}
export function privateNativePath(executionId:string, kind:PrivateNativeRef["kind"]):string {
  if(!/^[A-Za-z0-9][A-Za-z0-9_-]{10,127}$/.test(executionId)) throw new Error("PRIVATE_NATIVE_EXECUTION_INVALID");
  return "native-evidence/"+executionId+"/"+(kind==="profile_output"?"profile-native-output.json":"profile-semantic-judge.json");
}
export function privateNativeEvidenceRef(executionId:string,r:PrivateNativeRef):string {
  return "github-private://"+r.repository+"@"+r.commit+"/"+privateNativePath(executionId,r.kind)+"#sha256="+r.sha256;
}
async function readPrivatePinnedBytes(fetchFn:Fetcher, canonicalRepository:string, token:string,
  r:Pick<PrivateNativeRef,"repository"|"repository_id"|"commit"|"sha256">, path:string, exactScope:boolean):Promise<Uint8Array> {
  // Same installation membership, private repository, same verified owner, exact immutable commit;
  // the path is derived from the authorized execution, never accepted as arbitrary input.
  const member=await installationRepository(fetchFn,r.repository,token,exactScope);
  if(member.private!==true || member.id!==r.repository_id || member.archived===true || member.fork===true)
    throw new Error("PRIVATE_NATIVE_REPOSITORY_UNVERIFIED");
  const canonical=await githubActionsJson(fetchFn,"https://api.github.com/repos/"+canonicalRepository);
  if(!Number.isSafeInteger(canonical?.owner?.id) || member.owner?.id!==canonical.owner.id ||
     r.repository===canonicalRepository) throw new Error("PRIVATE_NATIVE_OWNER_MISMATCH");
  const obj=await githubActionsJson(fetchFn,"https://api.github.com/repos/"+r.repository+"/contents/"+path.split("/").map(encodeURIComponent).join("/")+"?ref="+r.commit,token,"PRIVATE_NATIVE_CONTENT",5000);
  if(obj?.type!=="file" || obj.path!==path || obj.encoding!=="base64" ||
     !Number.isSafeInteger(obj.size) || obj.size<2 || obj.size>200000 || typeof obj.content!=="string" ||
     obj.content.length>280000) throw new Error("PRIVATE_NATIVE_CONTENT_INVALID");
  const bytes=Uint8Array.from(atob(obj.content.replace(/\s/g,"")),c=>c.charCodeAt(0));
  const sha=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",bytes)),b=>b.toString(16).padStart(2,"0")).join("");
  if(bytes.length!==obj.size || sha!==r.sha256) throw new Error("PRIVATE_NATIVE_DIGEST_MISMATCH");
  return bytes;
}

export async function readPrivateNativeMaterial(fetchFn: Fetcher, canonicalRepository:string, token:string,
  executionId:string, r:PrivateNativeRef, exactScope=false):Promise<{material:Record<string,unknown>; evidence_ref:string}> {
  const bytes=await readPrivatePinnedBytes(fetchFn,canonicalRepository,token,r,privateNativePath(executionId,r.kind),exactScope);
  const material=JSON.parse(new TextDecoder("utf-8",{fatal:true}).decode(bytes));
  if(!material || typeof material!=="object" || Array.isArray(material)) throw new Error("PRIVATE_NATIVE_MATERIAL_INVALID");
  return {material,evidence_ref:privateNativeEvidenceRef(executionId,r)};
}

// DOC source variant of the same provider. The caller must supply the persisted
// catalogue projection and admitted RUN context, never Issue/RAW values as authority.
// No endpoint, token or effect permission is created by this candidate adapter.
type DocumentScope = {resolution_status:"RESOLVED"; execution_id:string; business:string; module:string; profile_code:string; skill_code:string};
type DocumentPin = Pick<PrivateNativeRef,"repository"|"repository_id"|"commit"|"sha256"> & {
  path:string; version:string; asset_code:string;
};
type DocumentBinding = DocumentScope & DocumentPin;
export async function readPrivateBoundDocument(fetchFn:Fetcher, canonicalRepository:string, token:string,
  scope:DocumentScope, binding:DocumentBinding, catalogue:Record<string,unknown>):Promise<{
    bytes:Uint8Array; receipt:DocumentBinding & {resolver_id:string; source_ref:string; effect_authority:false}
  }> {
  const scopeKeys=["execution_id","business","module","profile_code","skill_code"] as const;
  const pinKeys=["repository","repository_id","commit","sha256","path","version","asset_code"] as const;
  const declared=catalogue?.source_binding as Partial<DocumentBinding>|undefined;
  const exactPath=typeof binding?.path==="string" &&
    /^[A-Za-z0-9_.-]+(?:\/[A-Za-z0-9_.-]+)*$/.test(binding.path) &&
    binding.path.split("/").every(p=>p!=="."&&p!=="..");
  const ref=exactPath ? "github://"+binding.repository+"@"+binding.commit+"/"+binding.path : "";
  if(!scope || !binding || !declared || !exactPath || scope.resolution_status!=="RESOLVED" || binding.resolution_status!=="RESOLVED" ||
     !scopeKeys.every(k=>typeof scope[k]==="string" && scope[k].length>0 && scope[k]===binding[k] && (k==="execution_id" || declared[k]===binding[k])) ||
     !/^[A-Za-z0-9][A-Za-z0-9_-]{10,127}$/.test(binding.execution_id) ||
     !pinKeys.every(k=>declared[k]===binding[k]) ||
     typeof binding.repository!=="string" || !/^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(binding.repository) ||
     binding.repository.split("/").some(p=>p==="."||p==="..") ||
     !Number.isSafeInteger(binding.repository_id) || binding.repository_id<=0 ||
     typeof binding.commit!=="string" || typeof binding.sha256!=="string" || !/^[0-9a-f]{40}$/.test(binding.commit) || !/^[0-9a-f]{64}$/.test(binding.sha256) ||
     typeof binding.version!=="string" || !binding.version.trim() || typeof binding.asset_code!=="string" || !binding.asset_code.trim() ||
     catalogue.codigo_activo!==binding.asset_code || catalogue.tipo_activo!=="DOC" ||
     catalogue.subtipo_activo!=="PROGRAMMING_SPEC" || catalogue.estado_documental!=="CANDIDATO" ||
     catalogue.estado_operativo!=="READ_ONLY" || catalogue.runtime_estado!=="CANDIDATE_READ_ONLY" ||
     catalogue.version_normalizada!==binding.version || catalogue.url!==ref)
    throw new Error("PRIVATE_DOCUMENT_BINDING_MISMATCH");
  // Only the exact one-repository installation credential is admissible for DOC.
  const bytes=await readPrivatePinnedBytes(fetchFn,canonicalRepository,token,binding,binding.path,true);
  return {bytes,receipt:{execution_id:scope.execution_id,resolution_status:"RESOLVED",business:scope.business,
    module:scope.module,profile_code:scope.profile_code,skill_code:scope.skill_code,
    repository:binding.repository,repository_id:binding.repository_id,commit:binding.commit,
    path:binding.path,version:binding.version,sha256:binding.sha256,asset_code:binding.asset_code,
    resolver_id:"LF_GITHUB_SOURCE_READBACK_V1",source_ref:ref,effect_authority:false}};
}
