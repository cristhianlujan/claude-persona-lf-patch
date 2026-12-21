/** Governed, deterministic pre-write worker. No effect or approval is cached. */
import {buildReuseEvidence} from "./harness_reuse.ts";
const hex = /^[0-9a-f]{64}$/;
const git = /^[0-9a-f]{40}$/;
export const mode = "MEASURED_PATCH_V1";
type Data = Record<string,any>;
function canonical(x:any):string {
  if (Array.isArray(x)) return "["+x.map(canonical).join(",")+"]";
  if (x && typeof x==="object") return "{"+Object.keys(x).sort().map(k=>JSON.stringify(k)+":"+canonical(x[k])).join(",")+"}";
  return JSON.stringify(x);
}
async function hash(x:any) {
  const bytes=await crypto.subtle.digest("SHA-256",new TextEncoder().encode(canonical(x)));
  return Array.from(new Uint8Array(bytes), b=>b.toString(16).padStart(2,"0")).join("");
}
function gaps(p:Data):string[] {
  const x=p?.operational?.unmet_checks?.length ? p.operational.unmet_checks : p?.failed_dimensions;
  if(p?.decision!=="UPDATE_REQUIRED" || !Array.isArray(x) || !x.length || !x.every(s=>typeof s==="string" && s.trim()))
    throw Error("MEASURED_GAPS_REQUIRED");
  return [...new Set<string>(x)].sort();
}
export async function measuredInputs(ex:Data, contract:Data, selection:Data,
    gh:(path:string)=>Promise<any>) {
  const policy=contract?.allowed?.differential_inputs, rev=ex.manifest.initial_main_revision;
  const slug=selection.profile_slug;
  if(typeof slug!=="string" || !/^[a-z0-9][a-z0-9_]*$/.test(slug))return null;
  // Expand only policy paths. BEGIN and the DB candidate resolver check catalog ownership.
  const expand=(path:string)=>path.replaceAll("{slug}",slug);
  const catalog=policy?.target_source==="ACTIVE_PROFILE_CATALOG";
  const cfg=catalog ? {...policy,target:ex.target_code,
    rules:policy.rules.map((r:Data)=>({...r,prefixes:r.prefixes.map(expand)})),
    test_only_prefixes:policy.test_only_prefixes.map(expand)} : policy;
  const intent=selection.measured_patch, proof=selection.proof;
  if (!cfg || cfg.target!==ex.target_code || !git.test(rev) || !hex.test(contract.contract_sha) ||
      contract.contract_sha!==ex.manifest.contract_sha || intent?.mode!==mode ||
      !hex.test(intent.patch_sha256??"") || selection.source_head_sha!==rev ||
      selection.server_trust_context_valid!==true || selection.server_trust_context?.base_sha!==rev ||
      selection.server_trust_context?.proof_sha256!==proof?.proof_sha256 || !hex.test(proof?.proof_sha256??"") ||
      selection.selected_methods?.length!==0 || selection.no_additional_method_needed!==true ||
      ex.manifest.research_baseline_mode!=="NOT_REQUIRED") return null;
  const issues=gaps(proof);
  const [scope,plan]=cfg.rules;
  if(scope.step!=="change_scope" || plan.step!=="regression_plan" || plan.depends?.join()!==scope.step) return null;
  const root="profiles/"+selection.profile_slug+"/";
  if(ex.target_path!==root+"SKILL.md" || !scope.prefixes.includes(root)) return null;
  // Read directory entries at the immutable commit. A tree SHA covers all descendants.
  const listing=async (dir:string)=>{
    const a=await gh("/contents/"+dir+"?ref="+rev);
    if(!Array.isArray(a)||!a.length||a.length>=1000||new Set(a.map(v=>v.path)).size!==a.length ||
       !a.every(v=>["file","dir"].includes(v.type)&&git.test(v.sha)&&v.path===dir+"/"+v.name&&!v.name.includes("/")))
      throw Error("INCOMPLETE_DEPENDENCY_TREE");
    return a.map(v=>[v.path+(v.type==="dir"?"/":""),v.sha] as [string,string]);
  };
  const extras=[...new Set<string>([...scope.prefixes,...plan.prefixes].filter((p:string)=>!p.startsWith(root)))];
  const [files,external]=await Promise.all([listing(root.slice(0,-1)),Promise.all(extras.map(async p=>{
    const leaf=p.replace(/\/$/,""), dir=leaf.slice(0,leaf.lastIndexOf("/"));
    const hit=(await listing(dir)).find(([path])=>path===p);
    if(!hit && catalog && policy.optional_test_prefixes?.map(expand).includes(p))
      return [p,"ABSENT"] as [string,string]; // parent listing succeeded in full
    if(!hit)throw Error("DEPENDENCY_NOT_FOUND:"+p);
    return hit;
  }))]);
  if(!files.some(([path,sha])=>path===ex.target_path && sha===ex.manifest.initial_target_blob_sha)) return null;
  const tree=[...files,...external].sort(([a],[b])=>a<b?-1:a>b?1:0);
  const match=(p:string,q:string)=>q.endsWith("/")?p.startsWith(q):p===q;
  const test=(p:string)=>cfg.test_only_prefixes.some((q:string)=>match(p,q));
  const shared={
    intent_sha256:await hash([mode,intent.patch_sha256,issues]),target:ex.target_code,
    repository:ex.target_repo,path:ex.target_path,mode,model:"deterministic-template-v1",
    contract_sha256:contract.contract_sha,
    method_sha256:await hash([selection.selector_version,selection.selected_methods,selection.no_additional_method_needed,selection.method_execution_permitted]),
    evolution_sha256:await hash([proof.schema,proof.decision,proof.update_basis,proof.failed_dimensions,proof.score,proof.required,proof.blocking_codes,issues]),
    worker_sha256:await hash([mode,external.filter(([p])=>scope.prefixes.includes(p))])
  };
  const source=tree.filter(([p])=>!test(p)&&scope.prefixes.some((q:string)=>match(p,q)));
  const inputs=async (entries:any)=>({...shared,dependency_map_sha256:await hash([cfg,entries])});
  return {schema:"lf-profile-measured-inputs/v1",execution_id:ex.execution_id,revision:rev,steps:{
    change_scope:await inputs(source),regression_plan:await inputs(tree)
  }};
}

// Worker executes only on a miss. These fields are scoped to the fixed measurement task.
export function work(step:string,slug:string,unmet:string[]):Data {
  if(step==="change_scope")return {
    defect:"Unmet operational checks: "+unmet.join(", "),root_cause:"Profile verdicts diverge from measured expectations for "+unmet.join(", "),
    minimal_patch_scope:["profiles/"+slug+"/**"],preserved_constraints:["Preserve profile identity and runtime","No S26 regressions","No automatic promotion"]};
  if(step==="regression_plan")return {
    holdout:"Compare exact candidate against the bound baseline on S26 and operational coverage",
    positive_cases:unmet.map(x=>"Resolve "+x),negative_cases:["Retain all previously passing operational checks"],
    adversarial_cases:["Reject a structural or operational regression even if the total score improves"]};
  throw Error("UNSUPPORTED_MEASURED_STEP");
}
export function evaluateBuild(step:string,sel:Data,decision:Data,candidate:any,worker=work):Data {
  const unmet=gaps(sel.proof),slug=sel.profile_slug;
  if(!/^[a-z0-9][a-z0-9_]*$/.test(slug)||sel.measured_patch?.mode!==mode||decision.decision!=="UPDATE"||
      decision.evolution_mode!=="PATCH"||decision.scope_expansion_context||decision.profile_assessment_sha256!==sel.profile_assessment_sha256)
    throw Error("RECHECK_MEASURED_PATCH");
  const artifact=candidate ? candidate.evidence_payload : worker(step,slug,unmet);
  const valid=step==="change_scope" ?
    artifact?.minimal_patch_scope?.length===1 && artifact.minimal_patch_scope[0]==="profiles/"+slug+"/**" &&
    artifact.preserved_constraints?.length===3 && unmet.every(x=>artifact.defect?.includes(x)&&artifact.root_cause?.includes(x)):
    step==="regression_plan" && artifact?.positive_cases?.length===unmet.length &&
    unmet.every(x=>artifact.positive_cases.includes("Resolve "+x)) && artifact.negative_cases?.length>0 &&
    artifact.adversarial_cases?.length>0 && artifact.holdout?.includes("S26");
  if(!valid) throw Error("MEASURED_ARTIFACT_DOES_NOT_COVER_CURRENT_CHECKS");
  const judge={step_result:"STEP_PASS_WITH_EVIDENCE",blocking_codes:[],assertions_checked:[
    "Verified measurement "+sel.profile_assessment_sha256,"Patch "+sel.measured_patch.patch_sha256,
    "Current "+step+" covers "+unmet.length+" measured gaps for "+slug]};
  if(!candidate) return {...artifact,...judge};
  const built=buildReuseEvidence(candidate,candidate.claim,judge);
  if(!built.ok)throw Error(built.code);
  return built.evidence;
}
