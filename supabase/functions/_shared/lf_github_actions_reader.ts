// Shared read-only GitHub API transport. The broker v2 and lifecycle server
// reuse the same installation-token reader. No new broker action or permission.
type Fetcher = (input: string | URL | Request, init?: RequestInit) => Promise<Response>;
export async function githubActionsJson(fetchFn: Fetcher, url: string, token?: string, label="GITHUB_AUTH_READBACK",timeoutMs=15000): Promise<any> {
  const parsed=new URL(url);
  if (parsed.origin!=="https://api.github.com" || parsed.username || parsed.password) throw new Error("GITHUB_READBACK_URL_INVALID");
  const headers: Record<string,string> = {accept:"application/vnd.github+json",
    "x-github-api-version":"2022-11-28","user-agent":"lf-p0-exact-head-evidence-broker-v2"};
  if(token) headers.authorization="Bearer "+token;
  const res=await fetchFn(parsed.toString(),{headers,signal:AbortSignal.timeout(timeoutMs)});
  const raw=await res.text();
  if(!res.ok) throw new Error(label+"_"+res.status);
  return raw?JSON.parse(raw):null;
}
export function installationActionsReader(fetchFn: Fetcher, repository: string, token: string) {
  let authorized=false;
  return async (path:string):Promise<any>=>{
    if(!token)throw new Error("GITHUB_INSTALLATION_TOKEN_UNAVAILABLE");
    if(!authorized){
      // Same repository-membership proof used by broker v2; paginate, never
      // assume that a token present in the environment is an installation token.
      for(let page=1;page<=10;page++){
        const data=await githubActionsJson(fetchFn,"https://api.github.com/installation/repositories?per_page=100&page="+page,token);
        if(!Array.isArray(data?.repositories))throw new Error("GITHUB_INSTALLATION_REPOSITORY_UNVERIFIED");
        if(data.repositories.some((x:any)=>x?.full_name===repository)){authorized=true;break;}
        if(data.repositories.length<100)break;
      }
      if(!authorized)throw new Error("GITHUB_INSTALLATION_REPOSITORY_MISMATCH");
    }
    if(!/^\/(?:actions\/runs\/|pulls\/)/.test(path))throw new Error("GITHUB_CI_READ_PATH_INVALID");
    return await githubActionsJson(fetchFn,"https://api.github.com/repos/"+repository+path,token,"GITHUB_AUTH_READBACK",5000);
  };
}
