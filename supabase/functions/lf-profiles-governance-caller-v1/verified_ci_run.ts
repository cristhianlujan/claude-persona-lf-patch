// Pure, server-side CI readback following verified_proof_evidence.ts.
// Only the run id is requested. Repository, PR, HEAD, workflow and event are
// independently resolved from the governed execution. The caller cannot attest
// its own observation. G05 is applied by the existing database validator.
export type GitHubReader=(path:string)=>Promise<any>;
export type CiSubject={repository:string;pr:number;head_sha:string;workflow_ref:string;check_name:string;event:string;run_id:string;run_attempt?:number|null};
type Payload=Record<string,unknown>;
const sha=/^[0-9a-f]{40}$/;
const runRE=/^[1-9][0-9]{0,14}$/;
const statuses=new Set(["queued","in_progress","waiting","pending","requested","completed"]);
const conclusions=new Set(["success","failure","cancelled","timed_out","action_required","neutral","skipped","stale","startup_failure"]);
const benign=new Set(["success","neutral","skipped"]);
const integer=(v:unknown)=>typeof v==="number"&&Number.isSafeInteger(v)&&v>0;
class Rejected extends Error {}
const reject=(code:string):never=>{throw new Rejected(code);};
function validSubject(s:CiSubject):boolean {
  return /^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/.test(s.repository)&&integer(s.pr)&&sha.test(s.head_sha)
    &&runRE.test(s.run_id)&&/^\.github\/workflows\/[A-Za-z0-9_.-]+\.ya?ml$/.test(s.workflow_ref)
    &&typeof s.check_name==="string"&&s.check_name.length>0&&s.event==="pull_request"
    &&(s.run_attempt==null||integer(s.run_attempt));
}
function exactRun(run:any,s:CiSubject) {
  if(String(run?.id)!==s.run_id||run?.repository?.full_name!==s.repository
    ||run?.head_repository?.full_name!==s.repository||run?.head_sha!==s.head_sha
    ||run?.path?.split("@",1)[0]!==s.workflow_ref||run?.event!==s.event
    ||!integer(run?.run_attempt)||(s.run_attempt!=null&&run.run_attempt!==s.run_attempt)
    ||!Array.isArray(run?.pull_requests)||!run.pull_requests.some((p:any)=>p?.number===s.pr&&p?.head?.sha===s.head_sha))
    reject("CI_SUBJECT_MISMATCH");
  if(!statuses.has(run.status)||(run.status==="completed"?!conclusions.has(run.conclusion):run.conclusion!=null)
    ||!Number.isFinite(Date.parse(run.created_at)))reject("CI_RUN_STATE_INVALID");
}
async function jobsFor(gh:GitHubReader,run:any,s:CiSubject) {
  const rows:any[]=[];let count:number|null=null;
  for(let page=1;page<=100;page++){
    const data=await gh("/actions/runs/"+s.run_id+"/attempts/"+run.run_attempt+"/jobs?per_page=100&page="+page);
    if(!Array.isArray(data?.jobs)||!Number.isSafeInteger(data?.total_count)||data.total_count<0
      ||(count!==null&&count!==data.total_count))throw new Error("CI_JOBS_PAGINATION_INCOMPLETE");
    const total=Number(data.total_count);count=total;rows.push(...data.jobs);
    if(rows.length>=total)break;
    if(data.jobs.length===0)throw new Error("CI_JOBS_PAGINATION_INCOMPLETE");
  }
  if(count===null||rows.length!==count||new Set(rows.map(x=>x.id)).size!==rows.length)throw new Error("CI_JOBS_PAGINATION_INCOMPLETE");
  for(const j of rows){
    if(!integer(j.id)||String(j.run_id)!==s.run_id||j.head_sha!==s.head_sha
      ||(j.run_attempt!==undefined&&j.run_attempt!==run.run_attempt))reject("CI_JOB_SUBJECT_MISMATCH");
    if(!statuses.has(j.status)||(j.status==="completed"?!conclusions.has(j.conclusion):j.conclusion!=null))
      reject("CI_JOB_STATE_INVALID");
  }
  return rows;
}
function failureReport(jobs:any[],run:any):Payload|null {
  if(run.status!=="completed"||run.conclusion!=="failure")return null;
  const failures:Payload[]=[];
  for(const j of jobs){
    if(j.status!=="completed"||benign.has(j.conclusion))continue;
    failures.push({domain:"github_actions",code:"TESTING_OBLIGATIONS_CI_JOB_FAILED",action:"Diagnosticar y corregir el job exacto por D07.",job_id:j.id,job_name:j.name,conclusion:j.conclusion});
    if(!Array.isArray(j.steps))throw new Error("CI_FAILED_JOB_STEPS_UNAVAILABLE");
    for(const step of j.steps){
      if(step?.status==="completed"&&!benign.has(step.conclusion)){
        if(!integer(step.number)||typeof step.name!=="string"||!conclusions.has(step.conclusion))reject("CI_FAILED_STEP_INVALID");
        failures.push({domain:"github_actions",code:"TESTING_OBLIGATIONS_CI_STEP_FAILED",action:"Corregir el paso fallido y revalidar el mismo alcance.",job_id:j.id,step_number:step.number,step_name:step.name,conclusion:step.conclusion});
      }
    }
  }
  if(!failures.length)throw new Error("CI_FAILED_JOB_REPORT_UNAVAILABLE");
  return {verdict:"FAIL",failures,failure_count:failures.length,domains_not_run:[],source:"GITHUB_ACTIONS_JOBS_AND_STEPS"};
}
export async function verifyCiRun(input:{subject:CiSubject;gh:GitHubReader;backup?:GitHubReader;now?:()=>string}):Promise<Payload>{
  const s=input.subject;
  if(!validSubject(s))return {state:"REJECTED",code:"CI_SUBJECT_UNRESOLVED",verified:false};
  const read=async(gh:GitHubReader,source:string):Promise<Payload>=>{
    const run=await gh("/actions/runs/"+s.run_id);
    exactRun(run,s);
    // The current PR is an independent live check, not a caller field.
    const pr=await gh("/pulls/"+s.pr);
    if(pr?.number!==s.pr||pr?.head?.sha!==s.head_sha||pr?.head?.repo?.full_name!==s.repository
      ||pr?.base?.repo?.full_name!==s.repository)reject("CI_PR_HEAD_CHANGED");
    const jobs=await jobsFor(gh,run,s);
    const check=jobs.filter(j=>j.name===s.check_name);
    if(check.length>1)reject("CI_CHECK_AMBIGUOUS");
    if(run.status==="completed"&&(check.length!==1||check[0].status!=="completed"
      ||(run.conclusion==="success"&&check[0].conclusion!=="success")))reject("CI_CHECK_TERMINAL_MISMATCH");
    const now=(input.now??(()=>new Date().toISOString()))();
    if(!Number.isFinite(Date.parse(now))||Date.parse(now)<Date.parse(run.created_at))reject("CI_OBSERVATION_TIME_INVALID");
    const subject={repository:s.repository,pr:s.pr,head_sha:s.head_sha,run_id:s.run_id,
      run_attempt:run.run_attempt,workflow_ref:s.workflow_ref,check_name:s.check_name};
    const report=failureReport(jobs,run);
    const observation={...subject,evidence_schema_version:"ci-run-observation/v1",
      status:run.status,conclusion:run.status==="completed"?run.conclusion:null,
      created_at:run.created_at,observed_at:now,validation_report:report};
    return {state:"VERIFIED",verified:true,source,expected_subject:subject,observation,
      report_source:report?"GITHUB_ACTIONS_JOBS_AND_STEPS":null,
      source_refs:["/actions/runs/"+s.run_id,"/pulls/"+s.pr,"/actions/runs/"+s.run_id+"/attempts/"+run.run_attempt+"/jobs"]};
  };
  // A verified identity mismatch is a rejection, never retried against another
  // source to fish for an accepting verdict. Availability failures may use backup.
  const failures:Payload[]=[];
  for(const [gh,source] of [[input.gh,"SERVER_GITHUB_PUBLIC"],[input.backup,"SERVER_BROKER_V2_INSTALLATION_READER"]] as const){
    if(!gh)continue;
    try{return {...await read(gh,source),read_failures:failures};}
    catch(error){
      if(error instanceof Rejected)return {state:"REJECTED",code:error.message,verified:false,source,read_failures:failures};
      const code=error instanceof Error?error.message:"CI_READER_UNAVAILABLE";
      failures.push({source,code:/^[A-Z0-9_]{1,100}$/.test(code)?code:"CI_READER_UNAVAILABLE"});
    }
  }
  return {state:"UNAVAILABLE",code:"CI_READER_UNAVAILABLE",verified:false,read_failures:failures};
}
