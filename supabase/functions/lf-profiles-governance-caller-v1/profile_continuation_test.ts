import {creatorExactSourceSubject,creatorExactSourceFiles} from "./profile_continuation.ts";
import {verifyCiRun,type CiSubject} from "./verified_ci_run.ts";
import {handleHarnessLifecycle,verifyRepairSuccessor} from "./harness_lifecycle.ts";
import {githubActionsJson,installationActionsReader,privateNativeRef,readPrivateNativeMaterial,readPrivateBoundDocument} from "../_shared/lf_github_actions_reader.ts";
import {resolveOidcIdentity, type CallerConfig} from "./caller.ts";
import {deriveSuccessorId,trustedSuccessorContext,verifyEffectSkillSourceQa,creatorContinuityBlockCode,creatorRequiredFilesComplete,resolveCreationStepContract,resolveSkillCreationCursor,handleProfileContinuation,effectsBearingNativeSemanticReviewBlockCode,PROFILE_CONTINUATION_ACTIONS,PROFILE_CONTINUE_ACTION,PROFILE_SKILL_INVOKE_ACTION,PROFILE_SKILL_STEP_BATCH_ACTION,PROFILE_SOURCE_BIND_ACTION} from "./profile_continuation.ts";

function eq(a:unknown,b:unknown){if(JSON.stringify(a)!==JSON.stringify(b))throw Error("EXPECTED "+JSON.stringify(b)+" GOT "+JSON.stringify(a))}
const repo="test/lf";
const sha="a".repeat(40);
const config:CallerConfig={supabaseUrl:"https://example.supabase.co",serviceRoleKey:"test-only",repository:repo,repositoryId:"123",
recurationRef:"refs/heads/main",recurationWorkflowRef:repo+"/.github/workflows/lf-input-governance-recurate.yml@refs/heads/main",
recurationDispatchWorkflowRef:repo+"/.github/workflows/lf-input-governance-recurate-dispatch.yml@refs/heads/main",
recurationWorkflowName:"LF Input Governance Recuration",inputGovernanceSlug:"input-governance-agent-v1",
profileCreatorSlug:"run-creacion-perfil-lf",recurationTimeoutMs:149000,defaultTimeoutMs:120000};
const oidc={repository:repo,repository_id:"123",ref:"refs/heads/main",
workflow_ref:repo+"/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main",
event_name:"workflow_dispatch",environment:"lf-edge-deploy",run_id:"100",workflow_sha:sha};
const id="EXEC-PROFILE-GATE2-ABCD1234567890EF";
const digest="sha256:"+"b".repeat(64);
function network(overrides:Record<string,unknown>={},selectStatus="BOUND"){
  const calls:Array<{url:string;body:Record<string,unknown>|null}>=[];
  let state="SCREEN_SELECTION_REQUIRED";
  const fetchFn=async(input:string|URL|Request,init?:RequestInit)=>{
    const url=String(input),body=typeof init?.body==="string"?JSON.parse(init.body) as Record<string,unknown>:null;
    calls.push({url,body});
    let out:unknown;
    if(url.includes("/rest/v1/lf_operation_execution?"))out=[{
      execution_id:id,status:"IN_PROGRESS",operation_code:"EJECUCION_PERFIL_LF",
      target_type:"PERFIL",target_code:"PROFILE-A",target_repo:repo,
      target_path:"profiles/profile_a/SKILL.md",
      manifest:{executor_mode:"GPT_NATIVE",executor_provider:"OPENAI_CHATGPT_NATIVE",read_only:true,no_write:true,no_promotion:true,governed_repair_write:false,
        router_profile_handoff:{profile_code:"PROFILE-A",channel:"PRODUCTO",router_authorization_receipt:{
          profile_code:"PROFILE-A",profile_execution_allowed:true,effect_authority:false}}},
      ...overrides,
    }];
    else if(url.endsWith("/lf_router_profile_execution_handoff_validate_v1")){
      const handoff=(body?.p_handoff ?? {}) as Record<string,unknown>;
      const repair=(handoff.repair_execution_authority ?? {}) as Record<string,unknown>;
      out={valid:true,governed_repair_write_allowed:true,
        promotion_allowed:repair.promotion_allowed,
        profile_code:handoff.profile_code,profile_slug:handoff.profile_slug,
        repair_execution_authority_fingerprint_sha256:repair.fingerprint_sha256,
        fingerprint_sha256:handoff.fingerprint_sha256};
    }
    else if(url.endsWith("/lf_profile_execution_plan_for_run_v1")){
      out={status:"READY",operation_code:"EJECUCION_PERFIL_LF",profile_code:"PROFILE-A",
        steps:Array.from({length:11},(_,step_order)=>({step_order,step_id:"fixture_"+step_order})),
        skills:[{skill_code:"SKILL_FROM_DB",handler_fn:"fixture_readonly",effect:"READ_ONLY"}]};
    }
    else if(url.endsWith("/lf_profile_native_bridge_prepare_v1"))out={status:state,next_action:"RETRY_BRIDGE"};
    else if(url.endsWith("/lf_profile_screen_selector_semantic_submit_v1")){
      out={status:selectStatus};if(selectStatus==="BOUND")state="NATIVE_MODEL_INPUT_READY";
    }else if(url.endsWith("/lf_profile_native_bridge_record_output_v1")){
      out={status:"NATIVE_PRODUCER_VALIDATED",execution_id:id,profile_code:"PROFILE-A",
        clean_step_count:9,next_step:"semantic_judge"};
    }else if(url.endsWith("/lf_profile_native_bridge_record_semantic_v1")){
      out={status:"SEMANTIC_JUDGE_RECORDED",execution_id:id,profile_code:"PROFILE-A",
        clean_step_count:10,next_step:"report_output"};
    }else if(url.endsWith("/lf_profile_native_bridge_record_report_v1")){
      out={status:"PROFILE_EXECUTION_COMPLETED",execution_id:id,profile_code:"PROFILE-A",
        clean_step_count:11,execution_status:"COMPLETED",next_gate:"RETURN_TO_ROUTER"};
    }else throw Error("UNEXPECTED_URL "+url);
    return new Response(JSON.stringify(out),{status:200});
  };
  return {fetchFn,calls};
}
Deno.test("CT08: preserve RPC rejection codes without database text or private details",async()=>{
  for (const [http,code,status,expected] of [
    [400,"P0001",409,"P0001"], [403,"42501",409,"42501"], [409,"23505",409,"23505"],
    [500,"XX000",502,"PROFILE_CONTINUATION_RPC_TRANSPORT_FAILED"], [500,"57014",502,"PROFILE_CONTINUATION_RPC_TRANSPORT_FAILED"],
    [400,"57014",502,"PROFILE_CONTINUATION_RPC_TRANSPORT_FAILED"], [400,"40001",502,"PROFILE_CONTINUATION_RPC_TRANSPORT_FAILED"],
    [400,"55P03",502,"PROFILE_CONTINUATION_RPC_TRANSPORT_FAILED"],
    [400,"23505:PRIVATE-MARKER",409,"PROFILE_CONTINUATION_RPC_REJECTED"],
    [503,null,502,"PROFILE_CONTINUATION_RPC_TRANSPORT_FAILED"],
    [0,null,502,"PROFILE_CONTINUATION_RPC_TRANSPORT_FAILED"],
  ] as const) {
    const n=network();
    const out=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,{execution_id:id},config,async(url,init)=>{
      if(!String(url).endsWith("/lf_profile_execution_plan_for_run_v1"))return n.fetchFn(url,init);
      if(!http)throw Error("PRIVATE-MARKER");
      return Response.json({code,message:"PRIVATE-MARKER",details:"PRIVATE-MARKER",hint:"PRIVATE-MARKER"},{status:http});
    },sha);
    eq(out.status,status);
    const result=await out.json();
    eq(result.code,expected);
    eq(result.outcome,"BLOCKED");
    eq(JSON.stringify(result).includes("PRIVATE-MARKER"),false);
    if(code===expected)eq(result.sqlstate,code);
  }
});

Deno.test("CT08: name the raised rejection without its data",async()=>{
  for (const message of ["REPAIR_PROFILE_NOT_CURRENT: PRIVATE-MARKER","REPAIR_PROFILE_NOT_CURRENT","REPAIR_PROFILE_NOT_CURRENT x=PRIVATE-MARKER"]) {
    const n=network();
    const out=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,{execution_id:id},config,async(url,init)=>
      String(url).endsWith("/lf_profile_execution_plan_for_run_v1")
        ? Response.json({code:"P0001",message},{status:400}) : n.fetchFn(url,init),sha);
    eq(out.status,409);
    eq(await out.json(),{outcome:"BLOCKED",code:"REPAIR_PROFILE_NOT_CURRENT",sqlstate:"P0001"});
  }
});
Deno.test("continuation: exact OIDC workflow only",()=>{
  eq(resolveOidcIdentity(oidc,config).scope,"PROFILE_NATIVE_CONTINUATION_ONLY");
  eq(resolveOidcIdentity({...oidc,event_name:"issues"},config).scope,"PROFILE_NATIVE_CONTINUATION_ONLY");
  for(const wrong of [{...oidc,event_name:"push"},{...oidc,ref:"refs/heads/feature"},
    {...oidc,environment:"unprotected"},{...oidc,workflow_ref:"untrusted"}]){
    let blocked=false;try{resolveOidcIdentity(wrong,config)}catch{blocked=true}eq(blocked,true);
  }
});
Deno.test("continuation: profile path bound dynamically, never selected in code",async()=>{
  for(const target_path of ["profiles/profile_a/SKILL.md","profiles/profile_b/SKILL.md"]){
    const n=network({target_path});
    const out=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,{execution_id:id},config,n.fetchFn,sha);
    const b=await out.json();eq(out.status,200);eq(b.target_path,target_path);eq(n.calls.length,2);
    eq(b.operation_plan?.steps?.length,11);
    eq(b.operation_plan?.skills?.[0]?.skill_code,"SKILL_FROM_DB");
    eq(n.calls[1].body?.p_execution_id,id);
  }
});
Deno.test("continuation: missing optional skill decision never blocks SOURCE_BIND",async()=>{
  const n=network();
  const out=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,{
    execution_id:id},config,n.fetchFn,sha);
  const b=await out.json();
  eq(out.status,200);
  eq(b.outcome,"SOURCE_BINDING_REQUIRED");
  eq(n.calls.some(x=>x.url.endsWith("/lf_profile_skill_selection_run_bind_v1")),false);
});
Deno.test("continuation: explicit empty skill selection binds same RUN before source read",async()=>{
  const base=network();
  const requests:string[]=[];
  const fetchFn=async(input:string|URL|Request,init?:RequestInit):Promise<Response>=>{
    const url=String(input);
    requests.push(url);
    if(url.endsWith("/lf_profile_skill_selection_run_bind_v1"))
      return new Response(JSON.stringify({status:"BOUND",execution_id:id}),{status:200});
    return base.fetchFn(input,init);
  };
  const out=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,{
    execution_id:id,skill_selection_decision:{selected_skill_codes:[],
      reason:"Ninguna skill tiene contexto suficiente"}},config,fetchFn,sha);
  eq(out.status,200);
  eq(requests.some(x=>x.endsWith("/lf_profile_skill_selection_run_bind_v1")),true);
  eq((await out.json()).outcome,"SOURCE_BINDING_REQUIRED");
});
Deno.test("continuation: legacy skill field accepted ONLY on verified old RUN",async()=>{
  const old=network({created_at:"2026-11-14T18:30:00Z"});
  const fetchFn=async(input:string|URL|Request,init?:RequestInit):Promise<Response>=>{
    const url=String(input);
    if(url.endsWith("/lf_profile_skill_selection_run_bind_v1"))
      return new Response(JSON.stringify({status:"BOUND",execution_id:id}),{status:200});
    return old.fetchFn(input,init);
  };
  const out=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,{
    execution_id:id,skill_semantic_decision:{selected_skill_codes:[],
      reason:"Old RUN with explicit no optional skill"}},config,fetchFn,sha);
  eq(out.status,200);
  const newRun=network({created_at:"2026-11-14T20:00:00Z"});
  const blocked=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,{
    execution_id:id,skill_semantic_decision:{selected_skill_codes:[],
      reason:"Must not accept old name on new RUN"}},config,newRun.fetchFn,sha);
  eq(blocked.status,409);
  eq((await blocked.json()).code,"SKILL_SELECTION_LEGACY_ONLY_EXISTING_RUN");
});
Deno.test("continuation: screen semantic handoff preserves ordering and source",async()=>{
  const n=network();const draft={decision:"SELECTED",selected_screen_code:"DYNAMIC-SELECTED-CODE"};
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,screen_selection_draft:draft},config,n.fetchFn,sha);
  const body=await out.json();eq(out.status,200);eq(body.phase,"NATIVE_MODEL_INPUT_READY");
  eq(n.calls.map(c=>c.url.split("/").pop()?.split("?")[0]),[
    "lf_operation_execution","lf_profile_native_bridge_prepare_v1",
    "lf_profile_screen_selector_semantic_submit_v1","lf_profile_native_bridge_prepare_v1"]);
  eq(n.calls[2].body?.p_draft,draft);
});
Deno.test("CP2: continuation: combined screen and skill bind before the bridge can write Step40",async()=>{
  const n=network();
  const calls:string[]=[];
  const fetchFn=async(input:string|URL|Request,init?:RequestInit):Promise<Response>=>{
    const url=String(input);
    calls.push(url.split("/").pop()?.split("?")[0]??"");
    if(url.endsWith("/lf_profile_skill_selection_run_bind_v1"))
      return new Response(JSON.stringify({status:"BOUND",execution_id:id}),{status:200});
    return n.fetchFn(input,init);
  };
  const screen={decision:"SELECTED",selected_screen_code:"DYNAMIC-SELECTED-CODE"};
  const skill={selected_skill_codes:["INPUT_GOVERNANCE_CONTEXT_PACK"],
    reason:"Current screen and input require IG",review_mode:"CURRENT_CONTEXT_REVIEW"};
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,
    screen_selection_draft:screen,skill_selection_decision:skill,
  },config,fetchFn,sha);
  eq(out.status,200);
  eq((await out.json()).phase,"NATIVE_MODEL_INPUT_READY");
  eq(calls,["lf_operation_execution","lf_profile_screen_selector_semantic_submit_v1",
    "lf_profile_skill_selection_run_bind_v1","lf_profile_native_bridge_prepare_v1"]);
  eq(n.calls.find(x=>x.url.endsWith("/lf_profile_screen_selector_semantic_submit_v1"))?.body?.p_draft,screen);
});
Deno.test("CP2: continuation: combined decision rejects failed skill binding without executing Step40",async()=>{
  const n=network();
  const calls:string[]=[];
  const fetchFn=async(input:string|URL|Request,init?:RequestInit):Promise<Response>=>{
    const url=String(input);
    calls.push(url.split("/").pop()?.split("?")[0]??"");
    if(url.endsWith("/lf_profile_skill_selection_run_bind_v1"))
      return new Response(JSON.stringify({status:"BLOCKED",blocking_code:"SKILL_SELECTION_NOT_IN_ELIGIBLE_INPUT_CANDIDATES"}),{status:200});
    return n.fetchFn(input,init);
  };
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,
    screen_selection_draft:{decision:"SELECTED",selected_screen_code:"DYNAMIC-SELECTED-CODE"},
    skill_selection_decision:{selected_skill_codes:["INPUT_GOVERNANCE_CONTEXT_PACK"],reason:"IG"},
  },config,fetchFn,sha);
  eq(out.status,409);
  eq((await out.json()).code,"SKILL_SELECTION_NOT_IN_ELIGIBLE_INPUT_CANDIDATES");
  eq(calls,["lf_operation_execution","lf_profile_screen_selector_semantic_submit_v1",
    "lf_profile_skill_selection_run_bind_v1"]);
});
Deno.test("CP2: continuation: combined screen rejection never binds skill or executes Step40",async()=>{
  const n=network({},"BLOCKED");
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,
    screen_selection_draft:{decision:"SELECTED",selected_screen_code:"DYNAMIC-SELECTED-CODE"},
    skill_selection_decision:{selected_skill_codes:["INPUT_GOVERNANCE_CONTEXT_PACK"],reason:"IG"},
  },config,n.fetchFn,sha);
  eq(out.status,409);
  eq((await out.json()).code,"PROFILE_CONTINUATION_SCREEN_SELECTION_REJECTED");
  eq(n.calls.map(c=>c.url.split("/").pop()?.split("?")[0]),
    ["lf_operation_execution","lf_profile_screen_selector_semantic_submit_v1"]);
});

Deno.test("continuation: source-bound validator receipt records native output and advances to semantic judge",async()=>{
  const n=network();
  const receipt={
    schema:"PROFILE_OUTPUT_VALIDATION_RESULT_V1",
    status:"CANDIDATE_OUTPUT_PARITY_OBSERVED",
    structural_check_executed:true,
    profile_validator_executed:true,
    source_readback_matched:true,
    independent_review_executed:false,
    provider_attested:false,
    admission_authorized:false,
    profile_write_authorized:false,
    runtime_activation_authorized:false,
    blocking_codes:[],
    validator_errors:[],
    raw_output_sha256:"d".repeat(64),
  };
  const output={worker:"profile_a",traceability:{ig_open_work_resolution:[]}};
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,
    screen_selection_draft:{decision:"SELECTED",selected_screen_code:"DYNAMIC-SELECTED-CODE"},
    profile_output:output,validation_result:receipt,
    raw_evidence_ref:"actions://test/lf/runs/100/artifact/raw",
    validator_evidence_ref:"actions://test/lf/runs/100/artifact/validator",
  },config,n.fetchFn,sha);
  const body=await out.json();
  eq(out.status,200);eq(body.phase,"SEMANTIC_JUDGE_REQUIRED");
  eq(body.next_action,"PRODUCE_EVIDENCED_V3_AND_SUBMIT_GOVERNED_CONTINUATION");
  eq(body.governed_continuation?.schema_version,"LF_PROFILE_NATIVE_RESUME_REQUEST_V1");
  eq(body.governed_continuation?.issue_label,"lf-profile-resume-governed");
  eq(body.governed_continuation?.reuse_execution_id,true);
  eq(body.governed_continuation?.owner_reauthorization_required,false);
  eq(body.governed_continuation?.credential_route,"GITHUB_OIDC_TO_EDGE_ONLY");
  const record=n.calls.find(c=>c.url.endsWith("/lf_profile_native_bridge_record_output_v1"));
  if(!record)throw Error("record_output not called");
  eq(record.body?.p_profile_output,output);
  const validation=record.body?.p_validation as Record<string,unknown>;
  eq(validation.valid,true);eq(validation.blocking_codes,[]);
  eq((validation.source_bound_validation as Record<string,unknown>).status,"CANDIDATE_OUTPUT_PARITY_OBSERVED");
});
Deno.test("continuation: model cannot self-assert validator PASS",async()=>{
  const n=network();
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,
    screen_selection_draft:{decision:"SELECTED",selected_screen_code:"DYNAMIC-SELECTED-CODE"},
    profile_output:{worker:"profile_a"},
    validation_result:{valid:true,status:"PASS"},
    raw_evidence_ref:"actions://test/lf/runs/100/artifact/raw",
    validator_evidence_ref:"actions://test/lf/runs/100/artifact/validator",
  },config,n.fetchFn,sha);
  const body=await out.json();
  eq(out.status,409);eq(body.code,"PROFILE_NATIVE_OUTPUT_VALIDATOR_RECEIPT_NOT_PASS");
  eq(n.calls.some(c=>c.url.endsWith("/lf_profile_native_bridge_record_output_v1")),false);
});

function semanticReceipt(){
  const refs=["supabase://source/a"];
  const checks:Record<string,unknown>={};
  for(const key of [
    "context_resolution_valid","evidence_supported","decision_resolves_objective",
    "authority_resolution_valid","constraints_preserved","claims_authorized",
    "materiality_handled_correctly","tradeoff_defensible",
    "acceptance_detects_wrong_implementation","handoff_implementation_ready",
    "router_direct_consistency","counterfactual_trajectory",
  ]) checks[key]=key==="router_direct_consistency"
    ? {result:"not_applicable",applicability:"ROUTER_ONLY",
       reason:"ACT-0001 is the only governed runtime path; no direct counterpart was authorized.",
       source_refs:refs}
    : {result:true,reason:"supported by inspected current sources",source_refs:refs};
  const review={
    verdict:"PASS_REVIEWED_CURRENT_CONTEXT",decision_checks:checks,
    review_mode:"CURRENT_CONTEXT_REVIEW",reviewer_is_producer:true,producer_independence_proven:false,model_call_count:0,
    unsupported_claims:[],blocking_codes:[],source_refs:refs,resolved_context_refs:refs,
    router_direct_consistency:"NOT_TESTED",counterfactual_result:"PASS",
    candidate_sha256:"c".repeat(64),scope_packet_sha256:"s".repeat(64).replace(/s/g,"a"),
  };
  return {
    status:"PASS",verdict:"PASS_REVIEWED_CURRENT_CONTEXT",validator_status:"PASS",
    review_mode:"CURRENT_CONTEXT_REVIEW",reviewer_is_producer:true,producer_independence_proven:false,model_call_count:0,
    candidate_sha256:review.candidate_sha256,scope_packet_sha256:review.scope_packet_sha256,
    result:{verdict:"PASS_REVIEWED_CURRENT_CONTEXT",candidate_sha256:review.candidate_sha256,
      scope_packet_sha256:review.scope_packet_sha256,unsupported_claims:[],blocking_codes:[]},
    judge_v3_evidence:review,
  };
}
Deno.test("continuation: same-context semantic PASS records 70 and deterministic report 80",async()=>{
  const n=network();
  const receipt=semanticReceipt();
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,
    semantic_judge_result:receipt,
    semantic_evidence_ref:"actions://test/lf/runs/100/artifact/profile-semantic-judge.json",
  },config,n.fetchFn,sha);
  const body=await out.json();
  eq(out.status,200);eq(body.phase,"PROFILE_EXECUTION_COMPLETED");
  eq(body.next_gate,"RETURN_TO_ROUTER");
  eq(n.calls.some(c=>c.url.endsWith("/lf_profile_native_bridge_record_semantic_v1")),true);
  eq(n.calls.some(c=>c.url.endsWith("/lf_profile_native_bridge_record_report_v1")),true);
});
Deno.test("continuation: owner-authorized current-context V3 PASS remains honestly non-independent",async()=>{
  const n=network();
  const receipt=semanticReceipt() as Record<string,unknown>;
  const v3=receipt.judge_v3_evidence as Record<string,unknown>;
  for(const item of [receipt,v3]){
    item.verdict="PASS_REVIEWED_CURRENT_CONTEXT";
    item.review_mode="CURRENT_CONTEXT_REVIEW";
    item.producer_independence_proven=false;
    item.reviewer_is_producer=true;
    item.model_call_count=0;
  }
  (receipt.result as Record<string,unknown>).verdict="PASS_REVIEWED_CURRENT_CONTEXT";
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,
    semantic_judge_result:receipt,
    semantic_evidence_ref:"actions://test/lf/runs/100/artifact/current-context-review.json",
  },config,n.fetchFn,sha);
  const body=await out.json();
  eq(out.status,200);eq(body.phase,"PROFILE_EXECUTION_COMPLETED");
  const call=n.calls.find(c=>c.url.endsWith("/lf_profile_native_bridge_record_semantic_v1"));
  if(!call)throw Error("CURRENT_CONTEXT_SEMANTIC_NOT_RECORDED");
  eq((call.body?.p_semantic_judge_result as Record<string,unknown>).producer_independence_proven,false);
});
Deno.test("continuation: current-context review cannot falsely claim independence",async()=>{
  const n=network();
  const receipt=semanticReceipt() as Record<string,unknown>;
  const v3=receipt.judge_v3_evidence as Record<string,unknown>;
  for(const item of [receipt,v3]){
    item.verdict="PASS_REVIEWED_CURRENT_CONTEXT";
    item.review_mode="CURRENT_CONTEXT_REVIEW";
    item.model_call_count=0;
    item.producer_independence_proven=true;
    item.reviewer_is_producer=true;
  }
  (receipt.result as Record<string,unknown>).verdict="PASS_REVIEWED_CURRENT_CONTEXT";
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,
    semantic_judge_result:receipt,
    semantic_evidence_ref:"actions://test/lf/runs/100/artifact/current-context-review.json",
  },config,n.fetchFn,sha);
  eq(out.status,409);eq((await out.json()).code,"PROFILE_NATIVE_SEMANTIC_RECEIPT_NOT_PASS");
  eq(n.calls.some(c=>c.url.endsWith("/lf_profile_native_bridge_record_semantic_v1")),false);
});
Deno.test("continuation: current-context cannot omit counterfactual evidence",async()=>{
  const n=network();
  const receipt=semanticReceipt() as Record<string,unknown>;
  const v3=receipt.judge_v3_evidence as Record<string,unknown>;
  for(const item of [receipt,v3]){
    item.verdict="PASS_REVIEWED_CURRENT_CONTEXT";
    item.review_mode="CURRENT_CONTEXT_REVIEW";
    item.producer_independence_proven=false;
    item.reviewer_is_producer=true;
    item.model_call_count=0;
  }
  (receipt.result as Record<string,unknown>).verdict="PASS_REVIEWED_CURRENT_CONTEXT";
  v3.counterfactual_result=null;
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,
    semantic_judge_result:receipt,
    semantic_evidence_ref:"actions://test/lf/runs/100/artifact/current-context-review.json",
  },config,n.fetchFn,sha);
  eq(out.status,409);eq((await out.json()).code,"PROFILE_NATIVE_SEMANTIC_V3_EVIDENCE_INVALID");
});
Deno.test("continuation: Router-only N/A is not a fabricated comparison PASS",async()=>{
  const n=network();const receipt=semanticReceipt() as Record<string,unknown>;
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,
    semantic_judge_result:receipt,
    semantic_evidence_ref:"actions://test/lf/runs/100/artifact/independent.json",
  },config,n.fetchFn,sha);
  eq(out.status,200);eq((await out.json()).phase,"PROFILE_EXECUTION_COMPLETED");
});

Deno.test("continuation: Router-only check11 cannot self-assert true when not tested",async()=>{
  const n=network();const receipt=semanticReceipt() as Record<string,unknown>;
  const v3=receipt.judge_v3_evidence as Record<string,unknown>;
  const checks=v3.decision_checks as Record<string,unknown>;
  (checks.router_direct_consistency as Record<string,unknown>).result=true;
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,
    semantic_judge_result:receipt,
    semantic_evidence_ref:"actions://test/lf/runs/100/artifact/independent.json",
  },config,n.fetchFn,sha);
  eq(out.status,409);eq((await out.json()).code,"PROFILE_NATIVE_ROUTER_ONLY_APPLICABILITY_INVALID");
  eq(n.calls.some(c=>c.url.endsWith("/lf_profile_native_bridge_record_semantic_v1")),false);
});

Deno.test("continuation: claimed Router/direct PASS without paired authentic refs blocks",async()=>{
  const n=network();const receipt=semanticReceipt() as Record<string,unknown>;
  const v3=receipt.judge_v3_evidence as Record<string,unknown>;
  const checks=v3.decision_checks as Record<string,unknown>;
  v3.router_direct_consistency="PASS";
  Object.assign(checks.router_direct_consistency as Record<string,unknown>,{
    result:true,applicability:"AUTHORIZED_COMPARISON",
  });
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,
    semantic_judge_result:receipt,
    semantic_evidence_ref:"actions://test/lf/runs/100/artifact/independent.json",
  },config,n.fetchFn,sha);
  eq(out.status,409);eq((await out.json()).code,"PROFILE_NATIVE_ROUTER_DIRECT_COMPARISON_UNPROVEN");
  eq(n.calls.some(c=>c.url.endsWith("/lf_profile_native_bridge_record_semantic_v1")),false);
});

Deno.test("continuation: semantic review cannot self-assert PASS without V3 evidence",async()=>{
  const n=network();
  const receipt=semanticReceipt() as Record<string,unknown>;
  receipt.judge_v3_evidence={verdict:"PASS_REVIEWED_CURRENT_CONTEXT"};
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,
    semantic_judge_result:receipt,
    semantic_evidence_ref:"actions://test/lf/runs/100/artifact/profile-semantic-judge.json",
  },config,n.fetchFn,sha);
  const body=await out.json();
  eq(out.status,409);eq(body.code,"PROFILE_NATIVE_SEMANTIC_V3_EVIDENCE_INVALID");
  eq(n.calls.some(c=>c.url.endsWith("/lf_profile_native_bridge_record_semantic_v1")),false);
});
Deno.test("CT08: distinguish report rejection from semantic rejection",async()=>{
  const n=network();
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,finalize_report:true,
  },config,async(url,init)=>String(url).endsWith("/lf_profile_native_bridge_record_report_v1")
    ? Response.json({code:"23503",details:"PRIVATE-MARKER"},{status:409}) : n.fetchFn(url,init),sha);
  eq(out.status,409);
  eq(await out.json(),{outcome:"BLOCKED",code:"23503",sqlstate:"23503",phase:"REPORT_RECORD"});
});

Deno.test("continuation: report-only finalization uses existing bridge",async()=>{
  const n=network();
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,finalize_report:true,
  },config,n.fetchFn,sha);
  const body=await out.json();
  eq(out.status,200);eq(body.phase,"PROFILE_EXECUTION_COMPLETED");
  eq(n.calls.some(c=>c.url.endsWith("/lf_profile_native_bridge_record_report_v1")),true);
});

Deno.test("continuation: fail-closed role, source, and semantic decision",async()=>{
  for(const override of [{status:"SUCCEEDED"},{operation_code:"ACTUALIZACION_PERFIL_LF"},
    {target_path:"../secret"},{target_repo:"untrusted/repo"},{manifest:{read_only:true}}]){
    const n=network(override);
    const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
      execution_id:id,source_revision:sha,source_digest:digest},config,n.fetchFn,sha);
    eq(out.status,403);eq(n.calls.length,1);
  }
  const n=network();const mismatch=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:"c".repeat(40),source_digest:digest},config,n.fetchFn,sha);
  eq(mismatch.status,400);eq(n.calls.length,1);
  const rejectedNet=network({},"BLOCKED");
  const rejected=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,screen_selection_draft:{decision:"SELECTED"}},config,rejectedNet.fetchFn,sha);
  eq(rejected.status,409);
});

function manifestFor(mode:string|undefined,provider:string|undefined){
  const m:Record<string,unknown>={read_only:true,no_write:true,no_promotion:true,governed_repair_write:false,
    router_profile_handoff:{profile_code:"PROFILE-A",channel:"PRODUCTO",router_authorization_receipt:{
      profile_code:"PROFILE-A",profile_execution_allowed:true,effect_authority:false}}};
  if(mode!==undefined)m.executor_mode=mode;
  if(provider!==undefined)m.executor_provider=provider;
  return m;
}
Deno.test("continuation: GPT_NATIVE and CLAUDE_NATIVE are admitted with their own provider",async()=>{
  for(const [mode,provider] of [["GPT_NATIVE","OPENAI_CHATGPT_NATIVE"],["CLAUDE_NATIVE","ANTHROPIC_CLAUDE_NATIVE"]]){
    const n=network({manifest:manifestFor(mode,provider)});
    const out=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,{execution_id:id},config,n.fetchFn,sha);
    eq(out.status,200);
  }
});
Deno.test("continuation: mismatched, missing or remote executor is rejected",async()=>{
  for(const [mode,provider] of [["CLAUDE_NATIVE","OPENAI_CHATGPT_NATIVE"],["GPT_NATIVE","ANTHROPIC_CLAUDE_NATIVE"],
    ["CLAUDE_NATIVE",undefined],[undefined,"ANTHROPIC_CLAUDE_NATIVE"],["REMOTE_API","HETZNER"],["claude_native","ANTHROPIC_CLAUDE_NATIVE"]]){
    const n=network({manifest:manifestFor(mode,provider)});
    const out=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,{execution_id:id},config,n.fetchFn,sha);
    eq(out.status,403);
  }
});

const preModelClean = [
  "init_execution", "router", "profile_resolve", "profile_source_read",
  "input_validate", "context_admission", "research_baseline_freeze",
  "execute_profile", "output_validate",
];
function postModelNetwork(
  rows: Array<{step_id:string; status:string}>,
  cleanCount: number,
) {
  const base = network();
  const urls:string[] = [];
  const fetchFn = async (input:string|URL|Request, init?:RequestInit):Promise<Response> => {
    const url = String(input);
    urls.push(url);
    if (url.endsWith("/rest/v1/rpc/lf_profile_native_bridge_prepare_v1")) {
      return new Response(JSON.stringify({
        status:"BLOCKED", blocking_code:"BLOCK_PROFILE_NATIVE_BRIDGE_PRE_MODEL_STEP_COUNT",
        clean_step_count:cleanCount,expected_clean_step_count:7,
      }),{status:200});
    }
    if (url.includes("/rest/v1/lf_operation_execution_steps?")) {
      return new Response(JSON.stringify(rows),{status:200});
    }
    return base.fetchFn(input,init);
  };
  return {fetchFn,urls};
}
function cleanRows(includeSemantic=false) {
  const rows=preModelClean.map(step_id=>({step_id,status:"STEP_PASS_WITH_EVIDENCE"}));
  if(includeSemantic)rows.push({step_id:"semantic_judge",status:"STEP_PASS_WITH_EVIDENCE"});
  return rows;
}
Deno.test("continuation: post-model 9/11 goes to existing semantic judge, never pre-model",async()=>{
  const n=postModelNetwork(cleanRows(),9);
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,
  },config,n.fetchFn,sha);
  const body=await out.json();
  eq(out.status,200);eq(body.outcome,"CONTINUATION_REQUIRED");
  eq(body.phase,"SEMANTIC_JUDGE_REQUIRED");
  eq(body.result.next_step,"semantic_judge");
  eq(body.execution_id,id);
  eq(n.urls.filter(u=>u.includes("/lf_profile_native_bridge_prepare_v1")).length,1);
  eq(n.urls.filter(u=>u.includes("/lf_operation_execution_steps?")).length,1);
  eq(n.urls.some(u=>u.includes("/lf_record_profile_execution_step_v1")),false);
});
Deno.test("continuation: post-model 10/11 goes to report, never reruns semantic judge",async()=>{
  const n=postModelNetwork(cleanRows(true),10);
  const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,
  },config,n.fetchFn,sha);
  const body=await out.json();
  eq(out.status,200);eq(body.phase,"REPORT_OUTPUT_REQUIRED");
  eq(body.result.next_step,"report_output");
  eq(n.urls.some(u=>u.includes("/lf_record_profile_execution_step_v1")),false);
});
Deno.test("continuation: blocked or returned step80 retries report on the SAME RUN",async()=>{
  for(const [semantic,report,phase] of [
    ["STEP_PASS_WITH_EVIDENCE","BLOCKED_STEP_NOT_CLEAN","REPORT_OUTPUT_REQUIRED"],
    ["STEP_PASS_WITH_EVIDENCE","RETURN_TO_ROUTER","REPORT_OUTPUT_REQUIRED"],
    ["BLOCKED_STEP_NOT_CLEAN","BLOCKED_STEP_NOT_CLEAN",undefined],
    ["STEP_PASS_WITH_EVIDENCE","STEP_PASS_WITH_EVIDENCE",undefined],
  ]){
    const n=postModelNetwork([...cleanRows(),{step_id:"semantic_judge",status:semantic!},{step_id:"report_output",status:report!}],
      semantic==="STEP_PASS_WITH_EVIDENCE"?10:9);
    const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
      execution_id:id,source_revision:sha,source_digest:digest,
    },config,n.fetchFn,sha);
    const body=await out.json();
    eq(out.status,phase?200:409);eq(body.phase,phase);
    if(phase)eq(body.result.next_step,"report_output");
    else eq(body.code,"PROFILE_POST_MODEL_STEPS_NOT_CLEAN");
  }
});
Deno.test("continuation: blocked or returned step70 retries SAME RUN without bypassing predecessors",async()=>{
  for(const retryStatus of ["BLOCKED_STEP_NOT_CLEAN","RETURN_TO_ROUTER"]){
    const n=postModelNetwork([...cleanRows(),{step_id:"semantic_judge",status:retryStatus}],9);
    const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
      execution_id:id,source_revision:sha,source_digest:digest,
    },config,n.fetchFn,sha);
    const body=await out.json();
    eq(out.status,200);eq(body.outcome,"CONTINUATION_REQUIRED");
    eq(body.phase,"SEMANTIC_JUDGE_REQUIRED");
    eq(body.execution_id,id);eq(body.result.next_step,"semantic_judge");
    eq(body.result.clean_step_count,9);
    eq(n.urls.filter(u=>u.includes("/lf_operation_execution_steps?")).length,1);
    eq(n.urls.some(u=>u.includes("/lf_record_profile_execution_step_v1")),false);
  }
});
Deno.test("continuation: false clean count or unexpected step fails closed",async()=>{
  const cases=[
    {rows:cleanRows().map(x=>x.step_id==="output_validate"?{...x,status:"BLOCKED_STEP_NOT_CLEAN"}:x),count:9},
    {rows:[...cleanRows(),{step_id:"semantic_judge",status:"BLOCKED_STEP_NOT_CLEAN"}],count:10},
    {rows:[...cleanRows(),{step_id:"semantic_judge",status:"UNKNOWN"}],count:9},
    {rows:cleanRows(true),count:9},
    {rows:[...cleanRows().slice(0,8),{step_id:"unexpected",status:"STEP_PASS_WITH_EVIDENCE"}],count:9},
    {rows:cleanRows(),count:8},
  ];
  for(const c of cases) {
    const n=postModelNetwork(c.rows,c.count);
    const out=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
      execution_id:id,source_revision:sha,source_digest:digest,
    },config,n.fetchFn,sha);
    const body=await out.json();
    eq(out.status,409);eq(body.outcome,"BLOCKED");
    eq(n.urls.some(u=>u.includes("/lf_record_profile_execution_step_v1")),false);
  }
});

// --- skill invocation from a read-only profile through its own governed route ---
const mainSha="c".repeat(40),blobSha="d".repeat(40),readmeSha="e".repeat(40);
const gh:{fail:boolean;dir:boolean;ownerValid:boolean;ownerMissing:boolean}={
  fail:false,dir:false,ownerValid:true,ownerMissing:false};
const ownerProof={asset_code:"ACT-0045",root_path:"skills/profile_creator",
  readme_path:"skills/profile_creator/README.md",readme_blob_sha:readmeSha,main_sha:mainSha};
const callerId={method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",repository:repo,workflow_ref:oidc.workflow_ref,run_id:"100",workflow_sha:sha};
function skillNetwork(overrides:Record<string,unknown>={},invoke:{status:number;body:unknown}={status:200,body:{status:"COMPLETED",skill_run_id:"RUN-0123456789ABCDEFABCD",child_execution_id:"EXEC-SKILL-0123456789ABCDEF",effect_verified:false,next_action:"VERIFY_CHILD_OPERATION_BEFORE_PROFILE_CLOSE"}}){
  const n=network(overrides);
  const fetchFn=async(input:string|URL|Request,init?:RequestInit)=>{
    const url=String(input);
    if(url.startsWith("https://api.github.com/")){
      n.calls.push({url,body:null});
      if(gh.fail)return new Response("{}",{status:404});
      if(url.includes("/git/ref/heads/main"))return new Response(JSON.stringify({object:{sha:mainSha}}),{status:200});
      if(url.includes("/contents/skills/") && url.includes("/README.md?ref=")){
        if(gh.ownerMissing)return new Response("{}",{status:404});
        const line=gh.ownerValid?"- ACT-0045 is the governing asset for Profile Creator.":"- ACT-9999 is the governing asset.";
        return new Response(JSON.stringify({sha:readmeSha,type:"file",encoding:"base64",content:btoa(line)}),{status:200});
      }
      if(url.includes("/contents/"))return new Response(JSON.stringify(gh.dir?[{name:"a"}]:{sha:blobSha,type:"file"}),{status:200});
    }
    if(url.endsWith("/lf_profile_skill_invoke_selected_v1") || url.endsWith("/lf_skill_invoke_v1")){
      n.calls.push({url,body:typeof init?.body==="string"?JSON.parse(init.body) as Record<string,unknown>:null});
      return new Response(JSON.stringify(invoke.body),{status:invoke.status});
    }
    return n.fetchFn(input,init);
  };
  return {fetchFn,calls:n.calls};
}
const skillInput={target_code:"PERFIL-X-LF",target_path:"profiles/x/SKILL.md"};
Deno.test("skill invoke: action is in the native-continuation scope",()=>{
  eq((PROFILE_CONTINUATION_ACTIONS as readonly string[]).includes(PROFILE_SKILL_INVOKE_ACTION),true);
});
Deno.test("skill invoke: parent is the authenticated execution, never caller-supplied",async()=>{
  const n=skillNetwork();
  const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{
    execution_id:id,parent_execution_id:"EXEC-ATTACKER-0000000000",p_execution_id:"EXEC-ATTACKER-0000000000",
    skill_code:"PROFILE_UPDATE_APPLY",input:skillInput},config,n.fetchFn,sha,callerId);
  const b=await out.json();eq(out.status,200);eq(b.outcome,"SKILL_INVOKED");eq(b.result.child_execution_id,"EXEC-SKILL-0123456789ABCDEF");
  const call=n.calls.find(c=>c.url.endsWith("/lf_skill_invoke_v1"));
  eq(call?.body,{p_skill:"PROFILE_UPDATE_APPLY",p_execution_id:id,p_input:{...skillInput,_trusted:{main_sha:mainSha,target_blob_sha:blobSha,caller:callerId}}});
  eq(n.calls.some(c=>c.url.endsWith("/lf_profile_skill_invoke_selected_v1")),false);
});
Deno.test("skill invoke: invalid skill code or input never reaches the invoker",async()=>{
  for(const bad of [{skill_code:"profile_update_apply",input:skillInput},{skill_code:"X; DROP",input:skillInput},
    {skill_code:"PROFILE_UPDATE_APPLY",input:"text"},{skill_code:"PROFILE_UPDATE_APPLY",input:[1]},{skill_code:"PROFILE_UPDATE_APPLY"},{input:skillInput}]){
    const n=skillNetwork();
    const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{execution_id:id,...bad},config,n.fetchFn,sha,callerId);
    eq(out.status,400);eq(usedSkillInvoker(n),false);
  }
});
Deno.test("skill invoke: execution that is not a governed read-only profile run is refused before the invoker",async()=>{
  for(const o of [{status:"COMPLETED"},{operation_code:"ACTUALIZACION_PERFIL_LF"},
    {manifest:{executor_mode:"GPT_NATIVE",executor_provider:"OPENAI_CHATGPT_NATIVE",read_only:false,no_write:false,no_promotion:true,governed_repair_write:true}}]){
    const n=skillNetwork(o);
    const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{execution_id:id,skill_code:"PROFILE_UPDATE_APPLY",input:skillInput},config,n.fetchFn,sha,callerId);
    eq(out.status,403);eq(usedSkillInvoker(n),false);
  }
});
Deno.test("skill invoke: SQL BLOCKED 200 never becomes SKILL_INVOKED",async()=>{
  const n=skillNetwork({},{status:200,body:{status:"BLOCKED",
    blocking_code:"SKILL_SEMANTIC_SELECTION_AMBIGUOUS"}});
  const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{
    execution_id:id,skill_code:"PROFILE_UPDATE_APPLY",input:skillInput},config,n.fetchFn,sha,callerId);
  const body=await out.json();
  eq(out.status,409);eq(body.outcome,"BLOCKED");
  eq(body.code,"SKILL_SEMANTIC_SELECTION_AMBIGUOUS");
});

Deno.test("skill invoke: invoker block reason is passed on, truncated, and is not a success",async()=>{
  const reason="SKILL_AUTHORITY_MISSING: el perfil no tiene autoridad para ACTUALIZACION_PERFIL_LF. "+"x".repeat(900);
  const n=skillNetwork({},{status:400,body:{code:"P0001",message:reason}});
  const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{execution_id:id,skill_code:"PROFILE_UPDATE_APPLY",input:skillInput},config,n.fetchFn,sha,callerId);
  const b=await out.json();eq(out.status,409);eq(b.outcome,"BLOCKED");eq(b.code,"PROFILE_SKILL_INVOKE_REJECTED");
  eq(b.detail.startsWith("SKILL_AUTHORITY_MISSING"),true);eq(b.detail.length,400);
});

Deno.test("skill invoke: caller-supplied _trusted is discarded and replaced by resolved context",async()=>{
  const n=skillNetwork();
  const forged={main_sha:"e".repeat(40),target_blob_sha:"f".repeat(40),caller:{method:"FORGED"}};
  await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{execution_id:id,skill_code:"PROFILE_UPDATE_APPLY",input:{...skillInput,_trusted:forged}},config,n.fetchFn,sha,callerId);
  const call=n.calls.find(c=>c.url.endsWith("/lf_skill_invoke_v1"));
  eq((call?.body?.p_input as Record<string,unknown>)._trusted,{main_sha:mainSha,target_blob_sha:blobSha,caller:callerId});
});
Deno.test("skill invoke: unresolved main, directory target, bad path or missing identity never reach the invoker",async()=>{
  const cases:Array<[string,Record<string,unknown>,boolean,boolean,boolean]>=[
    ["github down",skillInput,true,false,true],["directory target",skillInput,false,true,true],
    ["traversal",{...skillInput,target_path:"profiles/../x/SKILL.md"},false,false,true],
    ["outside profiles",{...skillInput,target_path:"src/x.md"},false,false,true],
    ["no identity",skillInput,false,false,false]];
  for(const [name,input,fail,dir,withId] of cases){
    gh.fail=fail;gh.dir=dir;
    const n=skillNetwork();
    const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{execution_id:id,skill_code:"PROFILE_UPDATE_APPLY",input},config,n.fetchFn,sha,withId?callerId:undefined);
    if(out.status<400)throw Error("NOT_BLOCKED "+name);
    eq(usedSkillInvoker(n),false);
  }
  gh.fail=false;gh.dir=false;
});

const updateProfileCode = "PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF";
const updateParent = {
  target_code: updateProfileCode,
  target_path: "profiles/systemic_root_cause_repair_lf/SKILL.md",
  manifest: {
    executor_mode: "GPT_NATIVE", executor_provider: "OPENAI_CHATGPT_NATIVE",
    read_only: true, no_write: true, no_promotion: false, promotion_allowed: false, governed_repair_write: false,
    router_profile_handoff: {
      profile_code: updateProfileCode, channel: "PROGRAMACION", business: "LF",
      router_authorization_receipt: {profile_code: updateProfileCode, profile_execution_allowed: true, effect_authority: false},
    },
  },
};
const updateCaller = {...callerId, run_id: "47681765465"};
const updateChild = {
  status: "COMPLETED", skill_run_id: "RUN-0123456789ABCDEFABCD",
  child_execution_id: "EXEC-SKILL-0123456789ABCDEF", effect_verified: false,
  next_action: "VERIFY_CHILD_OPERATION_BEFORE_PROFILE_CLOSE",
};
function usedSkillInvoker(net: ReturnType<typeof skillNetwork>) {
  return net.calls.some(c => /\/lf_(?:profile_skill_invoke_selected|skill_invoke)_v1$/.test(c.url));
}

Deno.test("skill invoke: SKILL_UPDATE_APPLY uses the governed invoker with the bound parent and exact file",async()=>{
  const input={target_code:"ACT-0045",target_path:"skills/profile_creator/validators/compare_s26_profile_evolution_v1.py"};
  const n=skillNetwork(updateParent, {status: 200, body: updateChild});
  const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{
    execution_id:id,skill_code:"SKILL_UPDATE_APPLY",input},config,n.fetchFn,sha,updateCaller);
  const b=await out.json();eq(out.status,200);eq(b.outcome,"SKILL_INVOKED");
  eq(b.result,updateChild);
  const call=n.calls.find(c=>c.url.endsWith("/lf_skill_invoke_v1"));
  eq(call?.body,{p_skill:"SKILL_UPDATE_APPLY",p_execution_id:id,
    p_input:{...input,_trusted:{main_sha:mainSha,target_blob_sha:blobSha,caller:updateCaller,github_owner:ownerProof}}});
  eq(n.calls.some(c=>c.url.endsWith("/lf_profile_skill_invoke_selected_v1")),false);
  eq(n.calls.some(c=>c.url.includes("/contents/skills/profile_creator/validators/compare_s26_profile_evolution_v1.py?ref=")),true);
  eq(n.calls.some(c=>c.url.includes("/contents/skills/profile_creator/README.md?ref=")),true);
});

Deno.test("skill invoke: only SKILL_UPDATE_APPLY can resolve skills paths",async()=>{
  const input={target_code:"ACT-0045",target_path:"skills/profile_creator/validators/compare_s26_profile_evolution_v1.py"};
  for(const code of ["PROFILE_UPDATE_APPLY","RULE_UPDATE_APPLY","SKILL_UPDATE_APPLY_WRONG"]) {
    const n=skillNetwork();
    const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{
      execution_id:id,skill_code:code,input},config,n.fetchFn,sha,callerId);
    eq(out.status,400);
    eq(usedSkillInvoker(n),false);
  }
});

Deno.test("skill invoke: skill update fails closed on directories and traversal",async()=>{
  const bad=["skills/profile_creator","skills/../profile_creator/SKILL.md",
    "skills/profile_creator//SKILL.md","skills/profile_creator/../SKILL.md",
    "profiles/systemic_root_cause_repair_lf/SKILL.md","src/profile_creator/validators/x.py",
    "/skills/profile_creator/SKILL.md"];
  for(const target_path of bad){
    const n=skillNetwork();
    const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{
      execution_id:id,skill_code:"SKILL_UPDATE_APPLY",input:{target_code:"ACT-0045",target_path}
    },config,n.fetchFn,sha,callerId);
    eq(out.status,400);
    eq(usedSkillInvoker(n),false);
  }
});

Deno.test("skill invoke: update requires a target and rejects semantic selection fields", async () => {
  const input = {target_code: "ACT-0045", target_path: "skills/profile_creator/SKILL.md"};
  for (const [request, code] of [
    [{input: {target_code: input.target_code}}, "PROFILE_SKILL_TARGET_PATH_INVALID"],
    [{input, skill_selection_decision: {}}, "SKILL_UPDATE_NO_SEMANTIC_WRITE_SELECTION"],
    [{input, skill_semantic_decision: {}}, "SKILL_UPDATE_NO_SEMANTIC_WRITE_SELECTION"],
  ] as const) {
    const net = skillNetwork(updateParent);
    const result = await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION, {
      execution_id: id, skill_code: "SKILL_UPDATE_APPLY", ...request,
    }, config, net.fetchFn, sha, updateCaller);
    eq(result.status, 400);
    eq((await result.json()).code, code);
    eq(usedSkillInvoker(net), false);
  }
});

Deno.test("skill invoke: update propagates authorization denial and requires a verified child response", async () => {
  const input = {target_code: "ACT-0045", target_path: "skills/profile_creator/SKILL.md"};
  for (const [body, code] of [
    [{status: "BLOCKED", blocking_code: "SKILL_NOT_AUTHORIZED_FOR_PROFILE"}, "SKILL_NOT_AUTHORIZED_FOR_PROFILE"],
    [{...updateChild, child_execution_id: "EXEC-SKILL-FFFFFFFFFFFFFFFF"}, "SKILL_UPDATE_CHILD_READBACK_INVALID"],
    [{...updateChild, effect_verified: true}, "SKILL_UPDATE_CHILD_READBACK_INVALID"],
  ] as const) {
    const net = skillNetwork(updateParent, {status: 200, body});
    const result = await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION, {
      execution_id: id, skill_code: "SKILL_UPDATE_APPLY", input,
    }, config, net.fetchFn, sha, updateCaller);
    eq(result.status, 409);
    eq((await result.json()).code, code);
    eq(net.calls.filter(c => c.url.endsWith("/lf_skill_invoke_v1")).length, 1);
    eq(net.calls.some(c => c.url.endsWith("/lf_profile_skill_invoke_selected_v1")), false);
  }
});

Deno.test("skill invoke: skill update still discards caller forgery and rejects missing OIDC",async()=>{
  const input={target_code:"ACT-0045",target_path:"skills/profile_creator/SKILL.md"};
  const forged={main_sha:"f".repeat(40),target_blob_sha:"e".repeat(40),caller:{method:"FORGED"}};
  const n=skillNetwork(updateParent, {status: 200, body: updateChild});
  await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{
    execution_id:id,skill_code:"SKILL_UPDATE_APPLY",input:{...input,_trusted:forged}
  },config,n.fetchFn,sha,updateCaller);
  const call=n.calls.find(c=>c.url.endsWith("/lf_skill_invoke_v1"));
  eq((call?.body?.p_input as Record<string,unknown>)._trusted,
    {main_sha:mainSha,target_blob_sha:blobSha,caller:updateCaller,github_owner:ownerProof});
  const missing=skillNetwork();
  const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{
    execution_id:id,skill_code:"SKILL_UPDATE_APPLY",input
  },config,missing.fetchFn,sha,undefined);
  eq(out.status,500);eq(usedSkillInvoker(missing),false);
});

Deno.test("skill invoke: current README owner mismatch or absence stops before SQL",async()=>{
  const input={target_code:"ACT-0045",target_path:"skills/profile_creator/validators/compare_s26_profile_evolution_v1.py"};
  for(const [ownerValid,ownerMissing,expected] of [
    [false,false,"SKILL_UPDATE_OWNER_DECLARATION_MISMATCH"],
    [true,true,"SKILL_UPDATE_OWNER_README_UNAVAILABLE"],
  ] as const){
    gh.ownerValid=ownerValid; gh.ownerMissing=ownerMissing;
    const n=skillNetwork();
    const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{
      execution_id:id,skill_code:"SKILL_UPDATE_APPLY",input
    },config,n.fetchFn,sha,callerId);
    const body=await out.json();
    eq(out.status,409);eq(body.code,expected);
    eq(usedSkillInvoker(n),false);
  }
  gh.ownerValid=true; gh.ownerMissing=false;
});



Deno.test("skill invoke: first-update exact owner bootstrap reaches SQL but does not grant authority", async()=>{
  const fixtures = [
    {target_code:"ACT-0043",root:"skills/skill_creator",readme_sha:"f1e27d68ad593ce48a4ff9fc0b5146cdbf830fa2",content:"Operational identity: ACT-0043 — SKILL_CREATOR_LF_20260517_v0.2_CANDIDATO\nHistorical provenance only: ACT-0045"},
    {target_code:"LF_JUDGE_UPDATER",root:"skills/lf_judge_updater",readme_sha:"31bbc41b863dc9ffdf07aeae788cdd367f2b3319",content:"# Candidate\nACT-0043 child EXEC-SKILL-4F7370443A29DBD6."},
  ];
  for(const item of fixtures){
    for(const mode of ["exact","wrong-blob","wrong-content","wrong-root"]){
      const root=mode==="wrong-root"?"skills/other":item.root;
      const n=skillNetwork(updateParent,{status:200,body:{status:"BLOCKED",blocking_code:"SKILL_UPDATE_CHILD_CANONICAL_OWNER_NOT_VERIFIED"}});
      const wrapped=async(input:string|URL|Request,init?:RequestInit)=>{
        const url=String(input);
        if(url.includes("/contents/skills/")&&url.includes("/README.md?ref=")){
          const content=mode==="wrong-content"?"Historical citation only":item.content;
          return new Response(JSON.stringify({type:"file",encoding:"base64",sha:mode==="wrong-blob"?"a".repeat(40):item.readme_sha,content:btoa(String.fromCharCode(...new TextEncoder().encode(content)))}),{status:200});
        }
        return n.fetchFn(input,init);
      };
      const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{
        execution_id:id,skill_code:"SKILL_UPDATE_APPLY",
        input:{target_code:item.target_code,target_path:root+"/SKILL.md"}
      },config,wrapped,sha,updateCaller);
      eq(out.status,409);
      const b=await out.json();
      eq(b.code,mode==="exact"?"SKILL_UPDATE_CHILD_CANONICAL_OWNER_NOT_VERIFIED":"SKILL_UPDATE_OWNER_DECLARATION_MISMATCH");
      eq(usedSkillInvoker(n),mode==="exact");
    }
  }
});

// Existing native profile OIDC route: child step records only in the canonical
// ACTUALIZACION_SKILL_LF ledger; no new router or backend.
const skillChildId="EXEC-SKILL-49797550002EE84C";
const childPath="skills/profile_creator/validators/compare_s26_profile_evolution_v1.py";
function stepNetwork(options:{
  childOverride?:Record<string,unknown>;
  blockStep?:string;
  brokenReadback?:boolean;
}={}){
  const n=skillNetwork();
  const calls=n.calls;
  const recorded:string[]=[];
  const fetchFn=async(input:string|URL|Request,init?:RequestInit)=>{
    const url=String(input);
    const body=typeof init?.body==="string"?JSON.parse(init.body) as Record<string,unknown>:null;
    if(url.includes("/lf_operation_execution?")&&url.includes(skillChildId)){
      calls.push({url,body});
      const child={execution_id:skillChildId,status:"IN_PROGRESS",
        operation_code:"ACTUALIZACION_SKILL_LF",target_type:"SKILL",
        target_code:"ACT-0045",target_repo:repo,target_path:childPath,
        created_by_execution_id:id,manifest:{profile_handoff:{source_execution_id:id},
          router_governed_caller_code:"CALLER-GHA-NATIVE-SKILL-UPDATE-V1"},
        ...options.childOverride};
      return new Response(JSON.stringify([child]),{status:200});
    }
    if(url.endsWith("/lf_skill_update_child_step_v1")){
      calls.push({url,body});
      if(options.blockStep===body?.p_step)
        return new Response(JSON.stringify({outcome:"BLOCKED",
          code:"SKILL_UPDATE_PREWRITE_BINDING_NOT_PROVEN"}),{status:200});
      recorded.push(String(body?.p_step));
      return new Response(JSON.stringify({outcome:"STEP_RECORDED",
        step_id:body?.p_step,status:"STEP_PASS_WITH_EVIDENCE"}),{status:200});
    }
    if(url.includes("/lf_operation_execution_steps?")){
      calls.push({url,body});
      const rows=options.brokenReadback?[]:recorded.map(step_id=>(
        {step_id,status:"STEP_PASS_WITH_EVIDENCE"}));
      return new Response(JSON.stringify(rows),{status:200});
    }
    return n.fetchFn(input,init);
  };
  return {fetchFn,calls,recorded};
}
const stepNames=[
 "router","skill_resolve","baseline_read","change_scope","regression_plan",
 "pre_write_execution_binding_gate",
];
const stepItems=stepNames.map((step_id,i)=>({
 step_id,evidence_ref:"git:verified-step-"+i,
 evidence_payload:{blocking_codes:[],source:"authenticated-owner"},
}));

Deno.test("skill step: registered as existing native OIDC continuation action",()=>{
 eq((PROFILE_CONTINUATION_ACTIONS as readonly string[]).includes(
   PROFILE_SKILL_STEP_BATCH_ACTION),true);
});

Deno.test("CT08: child step retains the rejection code and recorded count",async()=>{
 const n=stepNetwork();
 const response=await handleProfileContinuation(PROFILE_SKILL_STEP_BATCH_ACTION,{
   execution_id:id,child_execution_id:skillChildId,steps:stepItems,
 },config,async(url,init)=>String(url).endsWith("/lf_skill_update_child_step_v1")
    ? Response.json({code:"42501",message:"PRIVATE-MARKER"},{status:403}) : n.fetchFn(url,init),sha,callerId);
 const b=await response.json();
 eq(response.status,409);eq(b.code,"42501");eq(b.steps_recorded,0);
 eq(JSON.stringify(b).includes("PRIVATE-MARKER"),false);
});

Deno.test("skill step: 6-step ordered batch records via exactly one canonical RPC per step",async()=>{
 const n=stepNetwork();
 const response=await handleProfileContinuation(PROFILE_SKILL_STEP_BATCH_ACTION,{
   execution_id:id,child_execution_id:skillChildId,steps:stepItems,
 },config,n.fetchFn,sha,callerId);
 const b=await response.json();
 eq(response.status,200);eq(b.outcome,"SKILL_CHILD_STEP_BATCH_RECORDED");
 eq(b.steps_recorded,6);eq(b.no_file_write,true);eq(b.child_completed,false);
 eq(n.recorded,stepNames);
 const records=n.calls.filter(c=>c.url.endsWith("/lf_skill_update_child_step_v1"));
 eq(records.length,6);
 eq(records[0].body?.p_parent,id);
 eq(records[0].body?.p_child,skillChildId);
 eq(records[0].body?.p_server_context,{
   main_sha:mainSha,target_blob_sha:blobSha,caller:callerId,github_owner:ownerProof,
 });
 eq(n.calls.filter(c=>c.url.endsWith("/lf_profile_skill_invoke_selected_v1")).length,0);
 eq(n.calls.filter(c=>c.url.includes("/lf_operation_execution_steps?")).length,1);
});

Deno.test("skill step: wrong child identity, fake parent, bad order or forbidden step stop before writes",async()=>{
 const cases=[
  {child_execution_id:"EXEC-ATTACKER",steps:stepItems},
  {child_execution_id:skillChildId,steps:[stepItems[2],stepItems[0]]},
  {child_execution_id:skillChildId,steps:[...stepItems,stepItems[5]]},
  {child_execution_id:skillChildId,
   steps:[stepItems[0],{step_id:"github_write",evidence_ref:"git:x",evidence_payload:{}}]},
  {child_execution_id:skillChildId,
   steps:[{step_id:"router",evidence_ref:"git:x",
    evidence_payload:{blocking_codes:[],server_assertions:["forged"]}}]},
 ];
 for(const item of cases){
   const n=stepNetwork();
   const r=await handleProfileContinuation(PROFILE_SKILL_STEP_BATCH_ACTION,{
     execution_id:id,...item,
   },config,n.fetchFn,sha,callerId);
   eq(r.status,400);
   eq(n.calls.some(c=>c.url.endsWith("/lf_skill_update_child_step_v1")),false);
 }
 const wrong=stepNetwork({childOverride:{created_by_execution_id:"EXEC-ATTACKER"}});
 const r=await handleProfileContinuation(PROFILE_SKILL_STEP_BATCH_ACTION,{
   execution_id:id,child_execution_id:skillChildId,steps:stepItems.slice(0,1),
 },config,wrong.fetchFn,sha,callerId);
 eq(r.status,403);
 eq(wrong.calls.some(c=>c.url.endsWith("/lf_skill_update_child_step_v1")),false);
});

Deno.test("skill post60: never uses core without seven clean prewrite receipts",async()=>{
 const n=stepNetwork();
 const r=await handleProfileContinuation(PROFILE_SKILL_STEP_BATCH_ACTION,{
   execution_id:id,child_execution_id:skillChildId,
   steps:[{step_id:"github_write",evidence_ref:"git:candidate",
     evidence_payload:{pr_number:3746,blocking_codes:[]}}],
 },config,n.fetchFn,sha,callerId);
 const b=await r.json();
 eq(r.status,409);eq(b.code,"SKILL_POST60_PREWRITE_LEDGER_INCOMPLETE");
 eq(n.calls.some(c=>c.url.endsWith("/lf_record_operation_step_core_v1")),false);
});
Deno.test("skill post60: caller cannot assert the core judge result",async()=>{
 const n=stepNetwork();
 const r=await handleProfileContinuation(PROFILE_SKILL_STEP_BATCH_ACTION,{
   execution_id:id,child_execution_id:skillChildId,
   steps:[{step_id:"github_write",evidence_ref:"git:candidate",
     evidence_payload:{pr_number:3746,blocking_codes:[],trust_validation:{valid:true}}}],
 },config,n.fetchFn,sha,callerId);
 eq(r.status,400);
 eq(n.calls.some(c=>c.url.endsWith("/lf_record_operation_step_core_v1")),false);
});


async function post60Mock(tamper=false,qaMode="legacy",qaFault=""){
 const targetPath=qaMode==="creator"?"skills/profile_creator/SKILL.md":qaMode==="example"?"skills/profile_creator/validators/validate_candidate_depth.py":childPath;
 const companionPath=qaMode==="example"?"skills/profile_creator/validators/test_pack_regression_preflight.py":"skills/profile_creator/validators/test_compare_s26_profile_evolution_v1.py";
 const n=stepNetwork({childOverride:{target_path:targetPath,manifest:{
   profile_handoff:{source_execution_id:id},
   router_governed_caller_code:"CALLER-GHA-NATIVE-SKILL-UPDATE-V1",
   pre_write_bound_write_plan_sha256:"f".repeat(64),
   pre_write_bound_main_revision:mainSha,
   pre_write_bound_target_blob_sha:blobSha,
   owner_provenance:{readme_blob_sha:readmeSha},
 }}});
 const candidate="def test_exact_binding():\n  return True\n";
 const hash=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",
   new TextEncoder().encode(candidate)))).map(x=>x.toString(16).padStart(2,"0")).join("");
 const gate={write_plan:[{path:targetPath,content_sha256:tamper?"0".repeat(64):hash}],
   write_plan_hash:"f".repeat(64),bound_revision:mainSha,source_blob_sha:blobSha};
 const pre=["init_execution","router","skill_resolve","baseline_read",
   "change_scope","regression_plan","pre_write_execution_binding_gate"];
 const ledger:Record<string,unknown>[]=pre.map((step_id,i)=>({
   step_order:i*10,step_id,status:"STEP_PASS_WITH_EVIDENCE",
   evidence_payload:i===6?gate:{},
 }));
 const headSha="b".repeat(40);
 const calls=n.calls;
 const fetchFn=async(input:string|URL|Request,init?:RequestInit):Promise<Response>=>{
   const url=String(input);
   const body=typeof init?.body==="string"?JSON.parse(init.body) as Record<string,unknown>:null;
   if(url.includes("/lf_operation_execution_steps?")){
     calls.push({url,body});
     return new Response(JSON.stringify(ledger),{status:200});
   }
   if(url.endsWith("/lf_record_operation_step_core_v1")){
     calls.push({url,body});
     ledger.push({step_id:body?.p_step_id,status:"STEP_PASS_WITH_EVIDENCE"});
     return new Response(JSON.stringify({outcome:"STEP_RECORDED",
       step_id:body?.p_step_id,status:"STEP_PASS_WITH_EVIDENCE"}),{status:200});
   }
   if(url.includes("/pulls/3746/files?"))
     return new Response(JSON.stringify(qaMode==="creator"?[{filename:targetPath}]:[{filename:targetPath},
       {filename:qaFault==="scope"?"skills/profile_creator/validators/test_unrelated.py":companionPath}]),{status:200});
   if(url.endsWith("/pulls/3746"))
     return new Response(JSON.stringify({number:3746,merged:false,
       head:{sha:headSha,ref:"fix/s26",repo:{full_name:repo}},
       base:{ref:"main",sha:mainSha}}),{status:200});
   if(url.includes("/git/ref/heads/main"))
     return new Response(JSON.stringify({object:{sha:mainSha}}),{status:200});
   if(url.includes("/contents/"+targetPath+"?ref="+mainSha))
     return new Response(JSON.stringify({sha:blobSha}),{status:200});
   if(url.includes("/contents/skills/profile_creator/README.md?ref="+mainSha))
     return new Response(JSON.stringify({sha:readmeSha}),{status:200});
   if(url.endsWith("/actions/runs/1001"))
     return new Response(JSON.stringify({name:"PASE",status:"completed",conclusion:"success",head_sha:headSha}),{status:200});
   if(url.endsWith("/actions/runs/1002"))
     return new Response(JSON.stringify({
       id:1002,
       name:(qaMode==="example"||qaMode==="creator")&&qaFault!=="s26"?"SALY Creative Order PG17 (isolated)":"LF S26 Native Validator Binding Regression",
       path:qaMode==="example"&&qaFault==="path"?".github/workflows/lf-profile-evolution-proof.yml":".github/workflows/saly-creative-order-create-pg17.yml",
       event:"pull_request",status:"completed",conclusion:"success",head_sha:qaFault==="stale"?"c".repeat(40):headSha,
       head_repository:{full_name:qaFault==="repo"?"other/repo":repo},pull_requests:[{number:qaFault==="wrong_pr"?999:3746}],run_attempt:1
     }),{status:200});
   if(qaMode==="example"&&url.includes("/contents/.github/workflows/saly-creative-order-create-pg17.yml?ref="))
     return new Response(JSON.stringify({sha:qaFault==="workflow_drift"&&url.endsWith(headSha)?"2".repeat(40):"1".repeat(40)}),{status:200});
   if(url.includes("/actions/runs/1002/attempts/1/jobs?"))
     return new Response(JSON.stringify({jobs:[{
       name:qaMode==="example"&&qaFault!=="job"?"LF Profile Creator example quality source-bound QA":"LF Profile Creator SKILL source-bound QA",head_sha:qaFault==="job_head"?"c".repeat(40):headSha,run_id:1002,
       status:"completed",conclusion:qaFault==="skipped"?"skipped":"success",
       steps:(qaMode==="example"?["Verify exact validator PR scope","Run exact example regression suite","Run existing candidate depth self-test"]:["Verify exact candidate source and preserve prior capabilities","Compose exact candidate on governed base","Validate PE10 current capture and historical tamper rejection","Run existing Creator pack validator","Run source-bound pack repair regressions"]).map(name=>({
         name,status:"completed",conclusion:qaFault==="step"&&["Run existing Creator pack validator","Run exact example regression suite"].includes(name)?"skipped":"success"
       }))
     }]}),{status:200});
   if(url.includes("/contents/"+targetPath+"?ref="+headSha))
     return new Response(JSON.stringify({type:"file",encoding:"base64",
       sha:"d".repeat(40),content:btoa(candidate)}),{status:200});
   if((qaMode==="legacy"||qaMode==="example")&&url.includes("/contents/"+companionPath+"?ref="+headSha))
     return new Response(JSON.stringify({sha:"e".repeat(40)}),{status:200});
   return n.fetchFn(input,init);
 };
 return {fetchFn,calls,ledger};
}
Deno.test("skill post60: exact GitHub SHA and frozen plan reach existing core 70/80",async()=>{
 const n=await post60Mock();
 const out=await handleProfileContinuation(PROFILE_SKILL_STEP_BATCH_ACTION,{
   execution_id:id,child_execution_id:skillChildId,
   steps:[{step_id:"github_write",evidence_ref:"git:write",
      evidence_payload:{pr_number:3746,blocking_codes:[]}},
     {step_id:"github_readback",evidence_ref:"git:readback",
      evidence_payload:{pr_number:3746,blocking_codes:[]}}],
 },config,n.fetchFn,sha,callerId);
 const b=await out.json();
 eq(out.status,200);eq(b.outcome,"SKILL_CHILD_STEP_BATCH_RECORDED");
 eq(b.steps_recorded,2);eq(b.no_file_write,true);
 const rpc=n.calls.filter(c=>c.url.endsWith("/lf_record_operation_step_core_v1"));
 eq(rpc.length,2);
 eq(rpc.map(c=>c.body?.p_step_id),["github_write","github_readback"]);
 eq((rpc[0].body?.p_trust_validation as Record<string,unknown>)?.source,
   "OIDC_EDGE_GITHUB_VERIFIED");
});
Deno.test("skill post60: candidate SHA mismatch fails before the SQL writer",async()=>{
 const n=await post60Mock(true);
 const out=await handleProfileContinuation(PROFILE_SKILL_STEP_BATCH_ACTION,{
   execution_id:id,child_execution_id:skillChildId,
   steps:[{step_id:"github_write",evidence_ref:"git:write",
     evidence_payload:{pr_number:3746,blocking_codes:[]}}],
 },config,n.fetchFn,sha,callerId);
 const b=await out.json();
 eq(out.status,409);eq(b.code,"SKILL_POST60_CANDIDATE_SHA256_MISMATCH");
 eq(n.calls.some(c=>c.url.endsWith("/lf_record_operation_step_core_v1")),false);
});

Deno.test("skill step: only exact OIDC identity can write ledger",async()=>{
 const n=stepNetwork();
 const r=await handleProfileContinuation(PROFILE_SKILL_STEP_BATCH_ACTION,{
   execution_id:id,child_execution_id:skillChildId,steps:stepItems.slice(0,1),
 },config,n.fetchFn,sha,undefined);
 eq(r.status,403);
 eq(n.calls.some(c=>c.url.endsWith("/lf_skill_update_child_step_v1")),false);
});

Deno.test("skill step: a rejected canonical step aborts batch without false success",async()=>{
 const n=stepNetwork({blockStep:"skill_resolve"});
 const r=await handleProfileContinuation(PROFILE_SKILL_STEP_BATCH_ACTION,{
   execution_id:id,child_execution_id:skillChildId,steps:stepItems.slice(0,3),
 },config,n.fetchFn,sha,callerId);
 const b=await r.json();
 eq(r.status,409);eq(b.outcome,"BLOCKED");
 eq(b.failed_step,"skill_resolve");eq(b.steps_recorded,1);
 eq(n.recorded,["router"]);
});

Deno.test("skill step: missing canonical readback is not a completed batch",async()=>{
 const n=stepNetwork({brokenReadback:true});
 const r=await handleProfileContinuation(PROFILE_SKILL_STEP_BATCH_ACTION,{
   execution_id:id,child_execution_id:skillChildId,steps:stepItems.slice(0,1),
 },config,n.fetchFn,sha,callerId);
 const b=await r.json();
 eq(r.status,409);eq(b.code,"SKILL_CHILD_STEP_READBACK_NOT_CLEAN");
});


function boundedRepairFixture(){
  const sha="b".repeat(64), fingerprint="a".repeat(64);
  const scope={target_type:"PANTALLA",target_hint:"B2B-CARGA-002"};
  const receipt={profile_code:"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF",
    profile_execution_allowed:true,effect_authority:false,
    authority_ref:"ROUTER_PROFILE_EXECUTION_AUTHORIZATION",
    operation_code:"EJECUCION_PERFIL_LF",action_code:"PROFILE_EXECUTION",
    request_sha256:sha,router_action_binding_sha256:"sha256:"+sha,
    fingerprint_sha256:fingerprint,scope};
  const repair={schema_version:"LF_SRCR_REPAIR_EXECUTION_AUTHORITY_V1",
    mode:"GOVERNED_REPAIR_WRITE",profile_code:"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF",
    operation_code:"EJECUCION_PERFIL_LF",profile_task_intent:"REPAIR_MISSING_PRODUCT_STRUCTURE",
    request_sha256:sha,router_authorization_fingerprint_sha256:fingerprint,
    router_action_binding_sha256:"sha256:"+sha,
    readback_required:true,rollback_required:true,promotion_allowed:false,
    automatic_impact:false,direct_profile_invocation_allowed:false,
    return_to_router_after_result:true,scope,fingerprint_sha256:"c".repeat(64)};
  return {target_code:"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF",
    target_path:"profiles/systemic_root_cause_repair_lf/SKILL.md",
    manifest:{executor_mode:"GPT_NATIVE",executor_provider:"OPENAI_CHATGPT_NATIVE",
      read_only:false,no_write:false,no_promotion:true,governed_repair_write:true,
      promotion_allowed:false,automatic_impact:false,
      repair_execution_authority:repair,
      router_profile_handoff:{profile_code:repair.profile_code,profile_slug:"systemic_root_cause_repair_lf",
        literal_request:"Reparar reglas de login B2B sin promocionar",
        fingerprint_sha256:"e".repeat(64),channel:"PRODUCTO",
        return_to_router_after_profile_result:true,repair_execution_authority:repair,
        router_authorization_receipt:receipt}}};
}
Deno.test("SRCR native source bind accepts only Router-bound governed repair for exact existing profile",async()=>{
  const n=network(boundedRepairFixture());
  const repairPlanFetch:typeof n.fetchFn=async(input,init)=>{
    const url=String(input);
    if(url.endsWith("/lf_profile_execution_plan_for_run_v1")){
      n.calls.push({url,body:typeof init?.body==="string"?JSON.parse(init.body):null});
      return new Response(JSON.stringify({status:"READY",operation_code:"EJECUCION_PERFIL_LF",
        profile_code:"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF",
        steps:Array.from({length:11},(_,step_order)=>({step_order,step_id:"fixture_"+step_order})),
        skills:[]}),{status:200});
    }
    return n.fetchFn(input,init);
  };
  const out=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,{execution_id:id},config,repairPlanFetch,sha);
  const body=await out.json();
  eq(out.status,200);eq(body.outcome,"SOURCE_BINDING_REQUIRED");
  eq(n.calls.some(c=>c.url.endsWith("/lf_profile_execution_plan_for_run_v1")),true);
});
Deno.test("SRCR governed repair remains forbidden for profile skill side action",async()=>{
  const n=skillNetwork(boundedRepairFixture());
  const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{
    execution_id:id,skill_code:"PROFILE_UPDATE_APPLY",input:skillInput},config,n.fetchFn,sha,callerId);
  eq(out.status,403);
  eq(usedSkillInvoker(n),false);
});
Deno.test("SRCR native repair denies any missing/forged Router evidence before SQL",async()=>{
  const base=boundedRepairFixture();
  const malformed=[
    {manifest:{...base.manifest,governed_repair_write:false}},
    {manifest:{...base.manifest,repair_execution_authority:{
      ...base.manifest.repair_execution_authority as object,profile_task_intent:"UNAUTHORIZED"}}},
    {manifest:{...base.manifest,repair_execution_authority:{
      ...base.manifest.repair_execution_authority as object,fingerprint_sha256:"forged"}}},
    {manifest:{...base.manifest,router_profile_handoff:{
      ...base.manifest.router_profile_handoff as object,repair_execution_authority:{mode:"FORGED"}}}},
    {target_path:"profiles/other/SKILL.md"},
    {target_code:"PERFIL-PRODUCT-DIRECTOR-LF"},
  ];
  for(const invalid of malformed){
    const n=network({...base,...invalid});
    const out=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,{execution_id:id},config,n.fetchFn,sha);
    eq(out.status,403);
    eq(n.calls.some(c=>c.url.endsWith("/lf_profile_execution_plan_for_run_v1")),false);
  }
  // The fixture returns 409 for missing downstream plan, not authority denial.
  for(const value of [true,false,undefined]){
    const manifest={...base.manifest,no_promotion:value};
    const n=network({...base,manifest});
    const out=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,{execution_id:id},config,n.fetchFn,sha);
    eq(out.status!==403,true);
    eq(n.calls.some(c=>c.url.endsWith("/lf_profile_execution_plan_for_run_v1")),true);
  }

});


Deno.test("Step70 uses the same procedure for governed writes and reads",()=>{
  for(const m of [{read_only:false,no_write:false,governed_repair_write:true},{read_only:true,no_write:true}]){
    eq(effectsBearingNativeSemanticReviewBlockCode(m,"CURRENT_CONTEXT_REVIEW"),null);
    for(const mode of ["INDEPENDENT_SEMANTIC","INDEPENDENT_EVAL_CONTEXT",undefined])
      eq(effectsBearingNativeSemanticReviewBlockCode(m,mode),"PROFILE_CURRENT_CONTEXT_REQUIRED");
  }
});

Deno.test("IG native context writer uses actual OIDC run and existing SRCR route, no nonce from Issue",async()=>{
  const n=network(boundedRepairFixture());
  const rpcParams:Array<Record<string,unknown>>=[];
  const fetchFn:typeof n.fetchFn=async(input,init)=>{
    const url=String(input);
    if(url.endsWith("/lf_ig_native_chat_receipt_append_v1")){
      rpcParams.push(JSON.parse(String(init?.body)) as Record<string,unknown>);
      return new Response(JSON.stringify({status:"RECEIPT_APPENDED",execution_id:id,kind:"REQUEST",seq:1,
        nonce:"e".repeat(48),frozen_bundle_sha256:"c".repeat(64)}),{status:200});
    }
    return n.fetchFn(input,init);
  };
  const resp=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,native_chat_receipt:{kind:"REQUEST",event:{}}},config,fetchFn,sha,{...callerId,run_id:"1000"});
  const body=await resp.json();
  eq(resp.status,200);eq(body.outcome,"NATIVE_CHAT_RECEIPT_RECORDED");
  eq(body.step_recorded,false);eq(body.step70_completed,false);
  eq(rpcParams[0]?.p_execution_id,id);eq(rpcParams[0]?.p_kind,"REQUEST");
  eq(rpcParams[0]?.p_event,{});
  eq(rpcParams[0]?.p_writer_receipt_ref,"actions://"+repo+"/runs/1000");
  // This is ONLY append provenance; never record Step70/Step80.
  eq(n.calls.some(x=>x.url.endsWith("/lf_profile_native_bridge_record_semantic_v1")),false);
});
Deno.test("IG native context writer rejects missing OIDC, forged ref, extra source fields",async()=>{
  const n=network(boundedRepairFixture());
  const base={execution_id:id,source_revision:sha,source_digest:digest,native_chat_receipt:{kind:"EXECUTOR",
    event:{executor_context_ref:"actions://fixture/source",producer_schema_id:"V0_6",
      producer_eval_id:"PROFILE_OUTPUT_VALIDATION_RESULT_V1",producer_profile_id:"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF"}}};
  for(const args of [
    {body:base,caller:undefined,status:403},
    {body:{...base,p_writer_receipt_ref:"actions://evil"},caller:{...callerId,run_id:"1000"},status:400},
    {body:base,caller:{...callerId,run_id:"forged"},status:403},
    {body:base,caller:{...callerId,method:"FORGED"},status:403},
  ]){
    const before=n.calls.length;
    const r=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,args.body,config,n.fetchFn,sha,args.caller);
    eq(r.status,args.status);
    eq(n.calls.slice(before).some(x=>x.url.includes("lf_ig_native_chat_receipt_append_v1")),false);
  }
});
Deno.test("IG native context append respects server BLOCK and cannot claim PASS",async()=>{
  const n=network(boundedRepairFixture());
  const fetchFn:typeof n.fetchFn=async(input,init)=>{
    if(String(input).endsWith("/lf_ig_native_chat_receipt_append_v1")){
      return new Response(JSON.stringify({status:"BLOCKED",blocking_code:"LF_NATIVE_CHAT_WRITER_SEQUENCE_DRIFT"}),{status:200});
    }
    return n.fetchFn(input,init);
  };
  const r=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,native_chat_receipt:{kind:"JUDGE",event:{review_mode:"INDEPENDENT_EVAL_CONTEXT"}}},
    config,fetchFn,sha,{...callerId,run_id:"1000"});
  const b=await r.json();eq(r.status,409);eq(b.code,"LF_NATIVE_CHAT_WRITER_SEQUENCE_DRIFT");
  eq(b.step_recorded,false);
});

Deno.test("CP2: E21 promotion=true accepts ONLY source-bound SQL validator decision; false remains valid",async()=>{
  const base=boundedRepairFixture();
  const upgrade=(allow:boolean)=>{
    const manifest=base.manifest as Record<string,unknown>;
    const repair={...manifest.repair_execution_authority as Record<string,unknown>,
      promotion_allowed:allow};
    const h=manifest.router_profile_handoff as Record<string,unknown>;
    return {...base,manifest:{...manifest,promotion_allowed:allow,
      repair_execution_authority:repair,
      router_profile_handoff:{...h,
        literal_request:allow?"Reparar y promocionar las reglas de login B2B":
          "Reparar las reglas de login B2B sin promocionar",
        repair_execution_authority:repair}}};
  };
  for(const allowed of [true,false]){
    const n=network(upgrade(allowed));
    const fetchFn:typeof n.fetchFn=async(input,init)=>{
      const url=String(input);
      if(url.endsWith("/lf_profile_execution_plan_for_run_v1"))
        return new Response(JSON.stringify({status:"READY",operation_code:"EJECUCION_PERFIL_LF",
          profile_code:"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF",
          steps:Array.from({length:11},(_,step_order)=>({step_order,step_id:"fixture_"+step_order})),
          skills:[]}),{status:200});
      return n.fetchFn(input,init);
    };
    const out=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,
      {execution_id:id},config,fetchFn,sha);
    eq(out.status,200);
    eq((await out.json()).outcome,"SOURCE_BINDING_REQUIRED");
    const sql=n.calls.find(x=>x.url.endsWith("/lf_router_profile_execution_handoff_validate_v1"));
    eq(Boolean(sql),true);
    eq((sql?.body?.p_handoff as Record<string,unknown>)?.profile_code,
      "PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF");
  }
  const allowed=upgrade(true);
  const n=network(allowed);
  const deniedFetch:typeof n.fetchFn=async(input,init)=>{
    if(String(input).endsWith("/lf_router_profile_execution_handoff_validate_v1"))
      return new Response(JSON.stringify({valid:false,promotion_allowed:false}),{status:200});
    return n.fetchFn(input,init);
  };
  const forbidden=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,
    {execution_id:id},config,deniedFetch,sha);
  eq(forbidden.status,403);
  eq((await forbidden.json()).code,"PROFILE_CONTINUATION_GOVERNED_READ_ONLY_AUTHORITY_REQUIRED");
  eq(n.calls.some(c=>c.url.endsWith("/lf_profile_execution_plan_for_run_v1")),false);

  const n2=network(allowed);
  const driftFetch:typeof n2.fetchFn=async(input,init)=>{
    if(String(input).endsWith("/lf_router_profile_execution_handoff_validate_v1"))
      return new Response(JSON.stringify({valid:true,governed_repair_write_allowed:true,
        promotion_allowed:false,profile_code:"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF"}),{status:200});
    return n2.fetchFn(input,init);
  };
  const drift=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,
    {execution_id:id},config,driftFetch,sha);
  eq(drift.status,403);
  const mismatch=network({...allowed,manifest:{...allowed.manifest,promotion_allowed:false}});
  const bad=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,
    {execution_id:id},config,mismatch.fetchFn,sha);
  eq(bad.status,403);
  eq(mismatch.calls.some(c=>c.url.includes("handoff_validate")),false);
});
Deno.test("CP2: E21 Edge resolves governed repair profile by SQL-validated handoff, not a literal code",async()=>{
  const base=boundedRepairFixture();
  const profile="PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF-V06-CANDIDATE";
  const slug="systemic_root_cause_repair_lf_v06_candidate";
  const repair={...base.manifest.repair_execution_authority as Record<string,unknown>,
    profile_code:profile};
  const handoff={...base.manifest.router_profile_handoff as Record<string,unknown>,
    profile_code:profile,profile_slug:slug,repair_execution_authority:repair,
    router_authorization_receipt:{...(
      base.manifest.router_profile_handoff as Record<string,unknown>).router_authorization_receipt as Record<string,unknown>,
      profile_code:profile}};
  const n=network({...base,target_code:profile,target_path:`profiles/${slug}/SKILL.md`,
    manifest:{...base.manifest,repair_execution_authority:repair,router_profile_handoff:handoff}});
  const fetchFn:typeof n.fetchFn=async(input,init)=>{
    if(String(input).endsWith("/lf_profile_execution_plan_for_run_v1"))
      return new Response(JSON.stringify({status:"READY",operation_code:"EJECUCION_PERFIL_LF",
        profile_code:profile,steps:Array.from({length:11},(_,i)=>({step_order:i,step_id:"fixture_"+i})),
        skills:[]}),{status:200});
    return n.fetchFn(input,init);
  };
  const out=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,
    {execution_id:id},config,fetchFn,sha);
  eq(out.status,200);
  eq((await out.json()).profile_code,profile);
});


Deno.test("P4: baseline missing returns typed same-run continuation; unauthorized envelope denied",async()=>{
  const base=network();
  const rpcCalls:string[]=[];
  let recorded=false;
  const fetchFn=async(input:string|URL|Request,init?:RequestInit):Promise<Response>=>{
    const url=String(input);
    rpcCalls.push(url);
    if(url.endsWith("/lf_profile_native_bridge_prepare_v1")){
      const pending={status:"BLOCKED",blocking_code:"BLOCK_PROFILE_NATIVE_BRIDGE_BASELINE_NOT_READY",
        baseline_result:{outcome:"BASELINE_REQUIRED",recorded:false,execution_id:id,
          research_baseline_contract:{contract_version:"PROFILE_RESEARCH_BASELINE_BINDING_V1"},
          baseline_receipt_ref:"supabase://steps/47",
          next_action:"INVOKE_SAME_PROFILE_MODEL_FOR_BASELINE_THEN_RETRY"}};
      return new Response(JSON.stringify(recorded?{status:"NATIVE_MODEL_INPUT_READY"}:pending),{status:200});
    }
    if(url.endsWith("/lf_profile_execution_research_baseline_v1")){
      recorded=true;
      return new Response(JSON.stringify({outcome:"STEP_RECORDED",status:"STEP_PASS_WITH_EVIDENCE",execution_id:id}),{status:200});
    }
    return base.fetchFn(input,init);
  };
  const initial=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,
    {execution_id:id,source_revision:sha,source_digest:digest},config,fetchFn,sha);
  const checkpoint=await initial.json();
  eq(initial.status,200);eq(checkpoint.phase,"RESEARCH_BASELINE_REQUIRED");
  eq(checkpoint.governed_continuation.reuse_execution_id,true);
  eq(rpcCalls.some(x=>x.endsWith("/lf_profile_execution_research_baseline_v1")),false);
  const wrong=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,
    {execution_id:id,source_revision:sha,source_digest:digest,
      baseline_envelope:{snapshot:{},baseline_digest:"wrong"}},config,fetchFn,sha);
  eq(wrong.status,400);eq((await wrong.json()).code,"PROFILE_BASELINE_ENVELOPE_INVALID");
  const good={snapshot:{source:"existing"},baseline_digest:"sha256:"+"a".repeat(64),
    capture_stage:"PRE_RESEARCH",input_digest:digest,profile_source_digest:digest,
    evidence_refs:["supabase://source/real"]};
  const resumed=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,
    {execution_id:id,source_revision:sha,source_digest:digest,baseline_envelope:good},
    config,fetchFn,sha);
  eq(resumed.status,200);eq((await resumed.json()).phase,"NATIVE_MODEL_INPUT_READY");
  eq(rpcCalls.filter(x=>x.endsWith("/lf_profile_execution_research_baseline_v1")).length,1);
});
Deno.test("P4: baseline envelope cannot be injected when not required",async()=>{
  const n=network();
  const body={execution_id:id,source_revision:sha,source_digest:digest,
    baseline_envelope:{snapshot:{},baseline_digest:"sha256:"+"a".repeat(64),
      input_digest:digest,profile_source_digest:digest,capture_stage:"C1",
      evidence_refs:["supabase://source/current"]}};
  const response=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,body,config,n.fetchFn,sha);
  eq(response.status,409);eq((await response.json()).code,"PROFILE_BASELINE_NOT_REQUESTED");
});

Deno.test("P4: Step47 recorder outcome cannot mask blocked deterministic status",async()=>{
  const base=network();let baselineStored=false;
  const fetchFn=async(input:string|URL|Request,init?:RequestInit):Promise<Response>=>{
    const url=String(input);
    if(url.endsWith("/lf_profile_native_bridge_prepare_v1"))
      return new Response(JSON.stringify({status:"BLOCKED",
        blocking_code:"BLOCK_PROFILE_NATIVE_BRIDGE_BASELINE_NOT_READY",
        baseline_result:{outcome:"BASELINE_REQUIRED",recorded:false,execution_id:id,
          next_action:"INVOKE_SAME_PROFILE_MODEL_FOR_BASELINE_THEN_RETRY"}}),{status:200});
    if(url.endsWith("/lf_profile_execution_research_baseline_v1")){
      baselineStored=true;
      return new Response(JSON.stringify({outcome:"STEP_RECORDED",
        status:"BLOCKED_STEP_NOT_CLEAN",execution_id:id}),{status:200});
    }
    return base.fetchFn(input,init);
  };
  const envelope={snapshot:{source:"fixture"},baseline_digest:"sha256:"+"c".repeat(64),
    capture_stage:"PRE_RESEARCH",input_digest:digest,profile_source_digest:digest,
    evidence_refs:["supabase://source/fixture"]};
  const response=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{
    execution_id:id,source_revision:sha,source_digest:digest,baseline_envelope:envelope
  },config,fetchFn,sha);
  eq(baselineStored,true);
  eq(response.status,409);eq((await response.json()).code,"PROFILE_BASELINE_RECORD_NOT_CLEAN");
});

Deno.test("skill-only continue binds explicit none before preparing Step40", async () => {
  const n = network();
  const calls: string[] = [];
  const fetchFn: typeof n.fetchFn = async (input, init) => {
    const name = String(input).split("/").pop()!.split("?")[0];
    calls.push(name);
    if (name === "lf_profile_skill_selection_run_bind_v1") {
      return Response.json({status: "BOUND"});
    }
    return n.fetchFn(input, init);
  };
  const response = await handleProfileContinuation(PROFILE_CONTINUE_ACTION, {
    execution_id: id, source_revision: sha, source_digest: digest,
    skill_selection_decision: {selected_skill_codes: [], reason: "Optional review deferred"},
  }, config, fetchFn, sha);
  eq(response.status, 200);
  eq(calls, ["lf_operation_execution", "lf_profile_skill_selection_run_bind_v1",
    "lf_profile_native_bridge_prepare_v1"]);
});

Deno.test("pending skill review returns a continuation with the refreshed plan", async () => {
  const n = network();
  const plan = {status: "READY", profile_code: "PROFILE-A", operation_code: "EJECUCION_PERFIL_LF",
    skill_selection_status: "SKILL_SELECTION_PENDING_FINDING"};
  const fetchFn: typeof n.fetchFn = async (input, init) =>
    String(input).endsWith("/lf_profile_native_bridge_prepare_v1")
      ? Response.json({status: "SKILL_SELECTION_REQUIRED", execution_id: id, operation_plan: plan})
      : n.fetchFn(input, init);
  const response = await handleProfileContinuation(PROFILE_CONTINUE_ACTION, {
    execution_id: id, source_revision: sha, source_digest: digest,
  }, config, fetchFn, sha);
  const body = await response.json();
  eq(response.status, 200);
  eq(body.phase, "SKILL_SELECTION_REQUIRED");
  eq(body.execution_id, id);
  eq(body.result.operation_plan, plan);
});

Deno.test("pending skill checkpoint for a different RUN is rejected", async () => {
  const n = network();
  const fetchFn: typeof n.fetchFn = async (input, init) =>
    String(input).endsWith("/lf_profile_native_bridge_prepare_v1")
      ? Response.json({status: "SKILL_SELECTION_REQUIRED", execution_id: id + "-other",
        operation_plan: {status: "READY", profile_code: "PROFILE-A",
          operation_code: "EJECUCION_PERFIL_LF", skill_selection_status: "SKILL_SELECTION_PENDING_FINDING"}})
      : n.fetchFn(input, init);
  const response = await handleProfileContinuation(PROFILE_CONTINUE_ACTION, {
    execution_id: id, source_revision: sha, source_digest: digest,
  }, config, fetchFn, sha);
  eq(response.status, 409);
  eq((await response.json()).code, "SKILL_SELECTION_CHECKPOINT_INVALID");
});

Deno.test("SC10 creation OIDC exact tree absence and direct invoker, without semantic selection",async()=>{
  const profile="PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF",target="SC10_TEST_NEW_SKILL",path="skills/sc10_test_new_skill";
  const rootSha="1".repeat(40),skillsSha="2".repeat(40);
  const ci={...callerId,run_id:"1234567890"};
  for(const business of ["LF","SALY"])for(const bad of ["none","exists","truncated","missing_tree","drift","forged_oidc","unauthorized","semantic","blocked_rpc","bad_child"]){
    const pf=bad==="unauthorized"?"PROFILE-A":profile;
    const n=network({target_code:pf,target_path:"profiles/systemic_root_cause_repair_lf/SKILL.md",manifest:{executor_mode:"GPT_NATIVE",executor_provider:"OPENAI_CHATGPT_NATIVE",read_only:true,no_write:true,no_promotion:true,governed_repair_write:false,router_profile_handoff:{profile_code:pf,channel:"PROGRAMACION",business,router_authorization_receipt:{profile_code:pf,profile_execution_allowed:true,effect_authority:false}}}});
    let refs=0;
    const fetchFn=async(input:string|URL|Request,init?:RequestInit)=>{
      const url=String(input);
      if(url.startsWith("https://api.github.com/")){
        n.calls.push({url,body:null});
        if(url.includes("/git/ref/heads/main"))return new Response(JSON.stringify({object:{sha:bad==="drift"&&++refs>1?"f".repeat(40):mainSha}}));
        if(url.includes("/git/commits/"))return new Response(JSON.stringify({sha:mainSha,tree:{sha:rootSha}}));
        if(url.endsWith("/git/trees/"+rootSha))return new Response(JSON.stringify({sha:rootSha,truncated:false,tree:[{path:"skills",type:"tree",sha:skillsSha}]}));
        if(url.endsWith("/git/trees/"+skillsSha)){
          if(bad==="missing_tree")return new Response("{}",{status:404});
          return new Response(JSON.stringify({sha:skillsSha,truncated:bad==="truncated",tree:bad==="exists"?[{path:"sc10_test_new_skill",type:"tree",sha:blobSha}]:[]}));
        }
        return new Response("{}",{status:404});
      }
      if(url.endsWith("/lf_skill_invoke_v1")){
        n.calls.push({url,body:JSON.parse(String(init?.body))});
        const result=bad==="blocked_rpc"?{status:"BLOCKED",blocking_code:"TEST_BLOCK"}:bad==="bad_child"?{status:"COMPLETED"}:{status:"COMPLETED",skill_run_id:"RUN-0123456789ABCDEF0123",child_execution_id:"EXEC-SKILL-0123456789ABCDEF",effect_verified:false,next_action:"VERIFY_CHILD_OPERATION_BEFORE_PROFILE_CLOSE"};
        return new Response(JSON.stringify(result));
      }
      return n.fetchFn(input,init);
    };
    const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{execution_id:id,skill_code:"SKILL_CREATE_APPLY",input:{target_code:target,target_path:path,_trusted:{forged:true}},...(bad==="semantic"?{skill_selection_decision:{selected_skill_codes:["SKILL_CREATE_APPLY"]}}:{})},config,fetchFn,sha,bad==="forged_oidc"?{...ci,method:"FORGED"}:ci);
    const call=n.calls.find(x=>x.url.endsWith("/lf_skill_invoke_v1"));
    eq(n.calls.some(x=>x.url.endsWith("/lf_profile_skill_invoke_selected_v1")),false);
    if(bad==="none"){
      eq(out.status,200);eq((await out.json()).outcome,"SKILL_INVOKED");
      eq(call?.body,{p_skill:"SKILL_CREATE_APPLY",p_execution_id:id,p_input:{target_code:target,target_path:path,_trusted:{main_sha:mainSha,caller:{...ci,native_method:ci.method,method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_SKILL_CREATE_V1"},github_target_absence:{target_code:target,root_path:path,main_sha:mainSha,root_tree_sha:rootSha,skills_tree_sha:skillsSha,target_absent:true,tree_truncated:false}}}});
    }else{
      eq(out.status>=400,true);
      eq(Boolean(call),["blocked_rpc","bad_child"].includes(bad));
    }
  }
});

Deno.test("profile creation uses the governed opener for a new LF profile", async () => {
  const profile = "PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF";
  const newTarget = {target_code:"PERFIL-LOCAL-TEST-LF",target_path:"profiles/local_test"};
  const processArchitect = {target_code:"PERFIL-PROCESS-ARCHITECT-LF",target_path:"profiles/process_architect"};
  const rootSha = "1".repeat(40), profilesSha = "2".repeat(40);
  const identity = {...callerId, run_id:"1234567890"};
  for (const bad of [
    "none","parent","channel","business","promotion","requested_promotion","bad_identity",
    "semantic","bad_destination","existing_destination","truncated","drift","blocked_rpc","bad_child",
  ]) {
    const owner = bad==="parent" ? "PROFILE-A" : profile;
    const n = network({
      target_code: owner,
      target_path:"profiles/systemic_root_cause_repair_lf/SKILL.md",
      manifest:{
        executor_mode:"GPT_NATIVE",executor_provider:"OPENAI_CHATGPT_NATIVE",
        read_only:true,no_write:true,governed_repair_write:false,promotion_allowed:bad==="promotion",
        router_profile_handoff:{
          profile_code:owner,channel:bad==="channel" ? "PRODUCTO" : "PROGRAMACION",
          business:bad==="business" ? "SALY" : "LF",
          router_authorization_receipt:{profile_code:owner,profile_execution_allowed:true,effect_authority:false},
        },
      },
    });
    const target = bad==="existing_destination" ? processArchitect
      : bad==="bad_destination" ? {...newTarget,target_path:"profiles/group/local_test"} : newTarget;
    const input = {...target, _trusted:{forged:true},
      ...(bad==="requested_promotion" ? {promotion_authorized:true} : {})};
    let refs = 0;
    const fetchFn:typeof n.fetchFn = async (request, init) => {
      const url = String(request);
      if (url.startsWith("https://api.github.com/")) {
        n.calls.push({url,body:null});
        if (url.includes("/git/ref/heads/main")) {
          refs++;
          return Response.json({object:{sha:bad==="drift" && refs>1 ? "f".repeat(40) : mainSha}});
        }
        if (url.endsWith("/git/commits/"+mainSha)) return Response.json({sha:mainSha,tree:{sha:rootSha}});
        if (url.endsWith("/git/trees/"+rootSha))
          return Response.json({sha:rootSha,truncated:false,tree:[{path:"profiles",type:"tree",sha:profilesSha}]});
        if (url.endsWith("/git/trees/"+profilesSha))
          return Response.json({sha:profilesSha,truncated:bad==="truncated",
            tree:[{path:"process_architect",type:"tree",sha:blobSha}]});
        throw Error("Unexpected GitHub path "+url);
      }
      if (url.endsWith("/lf_skill_invoke_v1")) {
        n.calls.push({url,body:JSON.parse(String(init?.body))});
        return Response.json(bad==="blocked_rpc" ? {status:"BLOCKED",blocking_code:"PROFILE_CREATE_CHILD_TARGET_RESERVED"}
          : bad==="bad_child" ? {status:"COMPLETED"} : updateChild);
      }
      return n.fetchFn(request,init);
    };
    const result = await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{
      execution_id:id,skill_code:"PROFILE_CREATE_APPLY",input,
      ...(bad==="semantic" ? {skill_selection_decision:{selected_skill_codes:["PROFILE_CREATE_APPLY"]}} : {}),
    },config,fetchFn,sha,bad==="bad_identity" ? {...identity,run_id:"invalid"} : identity);
    const call = n.calls.find(c=>c.url.endsWith("/lf_skill_invoke_v1"));
    eq(n.calls.some(c=>c.url.endsWith("/lf_profile_skill_invoke_selected_v1")),false);
    if (bad==="none") {
      eq(result.status,200);
      eq((await result.json()).result,updateChild);
      eq(call?.body,{p_skill:"PROFILE_CREATE_APPLY",p_execution_id:id,p_input:{...newTarget,
        _trusted:{main_sha:mainSha,caller:{...identity,native_method:identity.method,
          method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1"},github_target_absence:{
          target_code:newTarget.target_code,root_path:newTarget.target_path,main_sha:mainSha,
          root_tree_sha:rootSha,profiles_tree_sha:profilesSha,target_absent:true,tree_truncated:false}}}});
    } else {
      eq(result.ok,false);
      eq(Boolean(call),["blocked_rpc","bad_child"].includes(bad));
      if (bad==="existing_destination") eq((await result.json()).code,"PROFILE_CREATE_TARGET_ALREADY_EXISTS");
    }
  }
});

Deno.test("SC14 creation child uses same batch, canonical recorder and exact clean readback",async()=>{
 const profile="PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF", target="UI_VISIBLE_TEXT_CHECK",path="skills/ui_visible_text_check";
 const ci={...callerId,run_id:"1234567890"};
 for(const bad of ["none","operation","parent","handoff","caller","path","unknown_step","order","forged","blocked","readback"]){
  const n=network({target_code:profile,target_path:"profiles/systemic_root_cause_repair_lf/SKILL.md",
    manifest:{executor_mode:"GPT_NATIVE",executor_provider:"OPENAI_CHATGPT_NATIVE",
      read_only:true,no_write:true,no_promotion:false,promotion_allowed:false,governed_repair_write:false,
      router_profile_handoff:{profile_code:profile,channel:"PROGRAMACION",business:"LF",
        router_authorization_receipt:{profile_code:profile,profile_execution_allowed:true,effect_authority:false}}}});
  const recorded:string[]=[];
  const names=["init_execution","router","operational_source","pre_write_execution_binding_gate","github_write","github_readback","contract_judge","close","report_output"];
  const fetchFn=async(input:string|URL|Request,init?:RequestInit)=>{
    const url=String(input),body=typeof init?.body==="string"?JSON.parse(init.body):null;
    if(url.includes("/lf_operation_execution?")&&url.includes(skillChildId)){
      n.calls.push({url,body});
      return Response.json([{execution_id:skillChildId,status:"IN_PROGRESS",
       operation_code:bad==="operation"?"CREACION_CARD_LF":"CREACION_SKILL_LF",target_type:"SKILL",
       target_code:target,target_repo:repo,target_path:bad==="path"?"skills/../bad":path,
       created_by_execution_id:bad==="parent"?"EXEC-WRONG":id,
       manifest:{profile_handoff:{source_execution_id:bad==="handoff"?"EXEC-WRONG":id},
        router_governed_caller_code:bad==="caller"?"CALLER-GHA-NATIVE-SKILL-UPDATE-V1":"CALLER-GHA-NATIVE-SKILL-CREATE-V1",
        initial_main_revision:mainSha,github_target_absence:{target_code:target,root_path:path,main_sha:mainSha,
        root_tree_sha:"1".repeat(40),skills_tree_sha:"2".repeat(40),target_absent:true,tree_truncated:false}}}]);
    }
    if(url.includes("/lf_operation_step_contracts?")){
      n.calls.push({url,body});
      eq(url.includes("operation_code=eq.CREACION_SKILL_LF&status=eq.ACTIVE"),true);
      return Response.json(names.map((step_id,i)=>({step_id,step_order:i,execution_order:i*10,required_evidence_keys:["step_result","blocking_codes"]})));
    }
    if(url.endsWith("/lf_record_creacion_skill_step_v1")){
      n.calls.push({url,body});
      eq(body.p_execution_id,skillChildId);eq(body.p_actor_execution_id,id);
      eq(body.p_evidence_payload.step_result,"PENDING_SERVER_JUDGE");
      if(bad==="blocked")return Response.json({outcome:"BLOCKED",code:"FACTORY_JUDGE_BLOCKED"});
      recorded.push(body.p_step_id);
      return Response.json({outcome:"STEP_RECORDED",step_id:body.p_step_id,status:"STEP_CLEAN_PASS"});
    }
    if(url.includes("/lf_operation_execution_steps?")){
      n.calls.push({url,body});
      return Response.json(bad==="readback"?[]:recorded.map(step_id=>({step_id,status:"STEP_CLEAN_PASS"})));
    }
    return n.fetchFn(input,init);
  };
  const request=[{step_id:"router",evidence_ref:"supabase://router",evidence_payload:{router_read:"receipt",blocking_codes:[]}},
    {step_id:bad==="unknown_step"?"not_in_contract":"operational_source",evidence_ref:"supabase://source",evidence_payload:{source_read:"source",blocking_codes:[]}}];
  if(bad==="order")request.reverse();
  if(bad==="forged")Object.assign(request[0].evidence_payload,{step_result:"STEP_CLEAN_PASS"});
  const response=await handleProfileContinuation(PROFILE_SKILL_STEP_BATCH_ACTION,{execution_id:id,child_execution_id:skillChildId,steps:request},config,fetchFn,sha,ci);
  const out=await response.json();
  if(bad==="none"){
   eq(response.status,200);eq(out.operation_code,"CREACION_SKILL_LF");eq(out.steps_recorded,2);
   eq(out.next_step,"pre_write_execution_binding_gate");eq(out.child_completed,false);
  }else{
   eq(response.status>=400,true);
   if(["operation","parent","handoff","caller","path"].includes(bad))eq(out.code,"SKILL_CHILD_STEP_PARENT_CHILD_AUTHORITY_MISMATCH");
  }
  eq(n.calls.some(c=>c.url.endsWith("/lf_skill_update_child_step_v1")),false);
  eq(n.calls.filter(c=>c.url.endsWith("/lf_record_creacion_skill_step_v1")).length,
    bad==="none"||bad==="readback"?2:bad==="blocked"?1:0);
 }
});

// Exact active Profile Creator contract readback (2026-12-06); no execution or effect authority.
Deno.test("common creation contract: Profile Creator 40 steps preserve execution_order and write boundary",()=>{
 const rows=[{"step_id":"init_execution","step_order":0,"execution_order":0,"required_evidence_keys":["execution_row_created","execution_id","operation_code","target_type","status","step_result","blocking_codes"]},{"step_id":"router","step_order":1,"execution_order":10,"required_evidence_keys":["router_read","step_result","blocking_codes"]},{"step_id":"operational_source","step_order":2,"execution_order":20,"required_evidence_keys":["source_read","step_result","blocking_codes"]},{"step_id":"creator_asset","step_order":7,"execution_order":30,"required_evidence_keys":["act0045_checked","step_result","blocking_codes"]},{"step_id":"repo_matrix_read","step_order":3,"execution_order":40,"required_evidence_keys":["matriz_repos_lf_yaml_read","step_result","blocking_codes"]},{"step_id":"contract_read","step_order":4,"execution_order":50,"required_evidence_keys":["contrato_perfil_lf_yaml_read","step_result","blocking_codes"]},{"step_id":"repo_inventory_full","step_order":5,"execution_order":60,"required_evidence_keys":["repo_inventory_operational_report","step_result","blocking_codes"]},{"step_id":"destination_validate","step_order":6,"execution_order":70,"required_evidence_keys":["repo","branch","base_folder","package_root","artifact_type","destination_source"]},{"step_id":"intake","step_order":8,"execution_order":80,"required_evidence_keys":["intake_minimo","step_result","blocking_codes"]},{"step_id":"duplicate_check","step_order":9,"execution_order":90,"required_evidence_keys":["duplicate_checked","step_result","blocking_codes"]},{"step_id":"classification","step_order":10,"execution_order":100,"required_evidence_keys":["perfil_lf_classified","step_result","blocking_codes"]},{"step_id":"generic_vs_specific","step_order":11,"execution_order":110,"required_evidence_keys":["naming_validated","step_result","blocking_codes"]},{"step_id":"research_pack","step_order":12,"execution_order":120,"required_evidence_keys":["internal_public_trusted_sources","step_result","blocking_codes"]},{"step_id":"research_to_rules_matrix","step_order":13,"execution_order":130,"required_evidence_keys":["research_to_rules_matrix_present","step_result","blocking_codes"]},{"step_id":"decision_matrix","step_order":14,"execution_order":140,"required_evidence_keys":["decision_matrix_present","step_result","blocking_codes"]},{"step_id":"canonical_design","step_order":15,"execution_order":150,"required_evidence_keys":["design_complete","step_result","blocking_codes"]},{"step_id":"operational_evidence_pack_check","step_order":16,"execution_order":160,"required_evidence_keys":["required_files","selected_optional_files","optional_files_skipped","examples_status","fixtures_status","evals_status","judges_status","schemas_status"]},{"step_id":"step_depth_validation","step_order":31,"execution_order":170,"required_evidence_keys":["step_has_depth_evidence_payload","step_result","blocking_codes"]},{"step_id":"pack_internal_depth_validation","step_order":32,"execution_order":180,"required_evidence_keys":["pack_items_have_depth_matrix","step_result","blocking_codes"]},{"step_id":"examples_depth_validation","step_order":33,"execution_order":190,"required_evidence_keys":["examples_are_robust_and_testable","step_result","blocking_codes"]},{"step_id":"evals_depth_validation","step_order":34,"execution_order":200,"required_evidence_keys":["evals_are_executable_with_expected_result","step_result","blocking_codes"]},{"step_id":"judge_depth_validation","step_order":35,"execution_order":210,"required_evidence_keys":["judges_have_fail_if_thresholds_and_overrides","step_result","blocking_codes"]},{"step_id":"schema_depth_validation","step_order":36,"execution_order":220,"required_evidence_keys":["schemas_require_non_generic_evidence","step_result","blocking_codes"]},{"step_id":"output_modes_validation","step_order":37,"execution_order":230,"required_evidence_keys":["closed_output_modes_and_templates_present","step_result","blocking_codes"]},{"step_id":"blocking_overrides_validation","step_order":38,"execution_order":240,"required_evidence_keys":["blocking_overrides_prevent_weak_depth_close","step_result","blocking_codes"]},{"step_id":"completeness","step_order":17,"execution_order":250,"required_evidence_keys":["output_completeness","step_result","blocking_codes"]},{"step_id":"compatibility","step_order":18,"execution_order":260,"required_evidence_keys":["compatibility_checked","step_result","blocking_codes"]},{"step_id":"rubric","step_order":19,"execution_order":270,"required_evidence_keys":["rubric_result","step_result","blocking_codes"]},{"step_id":"sandbox","step_order":20,"execution_order":280,"required_evidence_keys":["sandbox_result","step_result","blocking_codes"]},{"step_id":"manifest","step_order":21,"execution_order":290,"required_evidence_keys":["manifest_present","step_result","blocking_codes"]},{"step_id":"rule_trace","step_order":22,"execution_order":300,"required_evidence_keys":["trace_present","step_result","blocking_codes"]},{"step_id":"partial_scope_guard","step_order":23,"execution_order":310,"required_evidence_keys":["no_partial_scope_bypass_or_blocked_scope_bypass_attempt","step_result","blocking_codes"]},{"step_id":"pre_destination_resolution_gate","step_order":39,"execution_order":315,"required_evidence_keys":["required_destination_roles","configured_destination_roles","missing_required_roles","write_plan"]},{"step_id":"pre_write_execution_binding_gate","step_order":30,"execution_order":320,"required_evidence_keys":["packet_id","candidate_hash","estado_recibido","write_plan_hash","files_ready","pre_write_gate_passed","no_blockers"]},{"step_id":"github_write","step_order":24,"execution_order":330,"required_evidence_keys":["repo","branch","written_files","commit_sha","partial_write_detected"]},{"step_id":"github_readback","step_order":25,"execution_order":340,"required_evidence_keys":["repo","branch","readback_files","sha_match_status","files_count"]},{"step_id":"evidence_log","step_order":26,"execution_order":350,"required_evidence_keys":["lf_eventos_if_available_and_no_scope_bypass","step_result","blocking_codes"]},{"step_id":"contract_judge","step_order":27,"execution_order":360,"required_evidence_keys":["required_steps_clean_pass","missing_contracts","missing_judges","generic_critical_contracts","judge_result"]},{"step_id":"close","step_order":28,"execution_order":370,"required_evidence_keys":["resultado","evidencia_minima","siguiente_gate","no_officialization_claim","open_blockers"]},{"step_id":"report_output","step_order":29,"execution_order":380,"required_evidence_keys":["act0046_report_or_execution_summary_with_scope_bypass_status","step_result","blocking_codes"]}];
 const plan=resolveCreationStepContract(rows);
 if(!plan)throw Error("PROFILE_CREATION_CONTRACT_UNRESOLVED");
 eq(plan.contracts.length,40);eq(plan.ordered.length,39);
 eq(plan.ordered[15],"operational_evidence_pack_check");
 eq(plan.ordered[plan.boundary-1],"pre_write_execution_binding_gate");
 eq(plan.ordered[plan.boundary],"github_write");eq(plan.ordered[plan.boundary+1],"github_readback");
 eq(resolveCreationStepContract([...rows].reverse())?.ordered,plan.ordered);
 eq(resolveCreationStepContract([...rows,rows[1]]),null);
 for(const step of ["init_execution","pre_write_execution_binding_gate","github_readback"]){eq(resolveCreationStepContract(rows.filter(x=>x.step_id!==step)),null);}
 eq(resolveCreationStepContract(rows.map(x=>x.step_id==="github_readback"?{...x,execution_order:330}:x)),null);
 eq(resolveCreationStepContract(rows.map(x=>x.step_id==="operational_evidence_pack_check"?{...x,required_evidence_keys:null}:x)),null);
});

Deno.test("creator step250: required inventory rejects missing and empty Git blobs",()=>{
 const empty="e69de29bb2d1d6434b8b29ae775ad8c2e48c5391";
 const full=new Map([["SKILL.md","a".repeat(40)],["README.md","b".repeat(40)]]);
 eq(creatorRequiredFilesComplete(["SKILL.md","README.md"],full),true);
 eq(creatorRequiredFilesComplete(["SKILL.md","missing.md"],full),false);
 eq(creatorRequiredFilesComplete(["SKILL.md","SKILL.md"],full),false);
 eq(creatorRequiredFilesComplete(["SKILL.md","README.md"],new Map<string,string>([...full].map(([p,sha]):[string,string]=>[p,p==="README.md"?empty:sha]))),false);
});

Deno.test("creator continuity: exact OIDC, stored grant, Train receipt and qualification",()=>{
 const cases=[["valid",{"execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_type":"PERFIL","status":"IN_PROGRESS","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","created_by_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","manifest":{"production_authorized":false,"runtime_enabled":false,"promotion_authorized":false,"github_write_executed":false,"documentary_preflight":{"candidate_source_tree_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}},{"schema_version":"LF_CREATOR_CONTINUITY_BINDING_V1","execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","repository":"cristhianlujan/claude-persona-lf-patch","historical_parent_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","scope":"PREWRITE_EVIDENCE_ONLY","production_authorized":false,"promotion_authorized":false,"github_write_allowed":false,"candidate_tree":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","operation_revision_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","bound_by_execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000"},{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","status":"COMPLETED","operation_code":"ACTUALIZACION_DB_LF","target_type":"MIGRATION","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","target_path":"supabase/migrations/20261206220000_lf_profile_creation_continuity_binding_v1.sql","manifest":{"producer":"lf-migration-merge-train","pr":"9999","train_run_id":"47700000000","router_authority_receipt":{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","fingerprint_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}}},{"method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","run_id":"47700000000","workflow_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",true,null],["missing_binding",{"execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_type":"PERFIL","status":"IN_PROGRESS","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","created_by_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","manifest":{"production_authorized":false,"runtime_enabled":false,"promotion_authorized":false,"github_write_executed":false,"documentary_preflight":{"candidate_source_tree_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}},null,{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","status":"COMPLETED","operation_code":"ACTUALIZACION_DB_LF","target_type":"MIGRATION","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","target_path":"supabase/migrations/20261206220000_lf_profile_creation_continuity_binding_v1.sql","manifest":{"producer":"lf-migration-merge-train","pr":"9999","train_run_id":"47700000000","router_authority_receipt":{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","fingerprint_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}}},{"method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","run_id":"47700000000","workflow_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",true,"CREATOR_CONTINUITY_BINDING_REQUIRED"],["wrong_parent",{"execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_type":"PERFIL","status":"IN_PROGRESS","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","created_by_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","manifest":{"production_authorized":false,"runtime_enabled":false,"promotion_authorized":false,"github_write_executed":false,"documentary_preflight":{"candidate_source_tree_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}},{"schema_version":"LF_CREATOR_CONTINUITY_BINDING_V1","execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","repository":"cristhianlujan/claude-persona-lf-patch","historical_parent_execution_id":"other","caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","scope":"PREWRITE_EVIDENCE_ONLY","production_authorized":false,"promotion_authorized":false,"github_write_allowed":false,"candidate_tree":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","operation_revision_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","bound_by_execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000"},{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","status":"COMPLETED","operation_code":"ACTUALIZACION_DB_LF","target_type":"MIGRATION","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","target_path":"supabase/migrations/20261206220000_lf_profile_creation_continuity_binding_v1.sql","manifest":{"producer":"lf-migration-merge-train","pr":"9999","train_run_id":"47700000000","router_authority_receipt":{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","fingerprint_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}}},{"method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","run_id":"47700000000","workflow_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",true,"CREATOR_CONTINUITY_BINDING_REQUIRED"],["documentary_identity",{"execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_type":"PERFIL","status":"IN_PROGRESS","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","created_by_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","manifest":{"production_authorized":false,"runtime_enabled":false,"promotion_authorized":false,"github_write_executed":false,"documentary_preflight":{"candidate_source_tree_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}},{"schema_version":"LF_CREATOR_CONTINUITY_BINDING_V1","execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","repository":"cristhianlujan/claude-persona-lf-patch","historical_parent_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","scope":"PREWRITE_EVIDENCE_ONLY","production_authorized":false,"promotion_authorized":false,"github_write_allowed":false,"candidate_tree":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","operation_revision_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","bound_by_execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000"},{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","status":"COMPLETED","operation_code":"ACTUALIZACION_DB_LF","target_type":"MIGRATION","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","target_path":"supabase/migrations/20261206220000_lf_profile_creation_continuity_binding_v1.sql","manifest":{"producer":"lf-migration-merge-train","pr":"9999","train_run_id":"47700000000","router_authority_receipt":{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","fingerprint_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}}},{"method":"GITHUB_ACTIONS_OIDC_EXACT_PROFILE_CREATOR_DOCUMENTARY_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","run_id":"47700000000","workflow_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",true,"CREATOR_CONTINUITY_OIDC_INVALID"],["no_actor",{"execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_type":"PERFIL","status":"IN_PROGRESS","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","created_by_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","manifest":{"production_authorized":false,"runtime_enabled":false,"promotion_authorized":false,"github_write_executed":false,"documentary_preflight":{"candidate_source_tree_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}},{"schema_version":"LF_CREATOR_CONTINUITY_BINDING_V1","execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","repository":"cristhianlujan/claude-persona-lf-patch","historical_parent_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","scope":"PREWRITE_EVIDENCE_ONLY","production_authorized":false,"promotion_authorized":false,"github_write_allowed":false,"candidate_tree":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","operation_revision_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","bound_by_execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000"},null,{"method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","run_id":"47700000000","workflow_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",true,"CREATOR_CONTINUITY_TRAIN_RECEIPT_INVALID"],["open_actor",{"execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_type":"PERFIL","status":"IN_PROGRESS","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","created_by_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","manifest":{"production_authorized":false,"runtime_enabled":false,"promotion_authorized":false,"github_write_executed":false,"documentary_preflight":{"candidate_source_tree_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}},{"schema_version":"LF_CREATOR_CONTINUITY_BINDING_V1","execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","repository":"cristhianlujan/claude-persona-lf-patch","historical_parent_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","scope":"PREWRITE_EVIDENCE_ONLY","production_authorized":false,"promotion_authorized":false,"github_write_allowed":false,"candidate_tree":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","operation_revision_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","bound_by_execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000"},{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","status":"IN_PROGRESS","operation_code":"ACTUALIZACION_DB_LF","target_type":"MIGRATION","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","target_path":"supabase/migrations/20261206220000_lf_profile_creation_continuity_binding_v1.sql","manifest":{"producer":"lf-migration-merge-train","pr":"9999","train_run_id":"47700000000","router_authority_receipt":{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","fingerprint_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}}},{"method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","run_id":"47700000000","workflow_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",true,"CREATOR_CONTINUITY_TRAIN_RECEIPT_INVALID"],["stale_revision",{"execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_type":"PERFIL","status":"IN_PROGRESS","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","created_by_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","manifest":{"production_authorized":false,"runtime_enabled":false,"promotion_authorized":false,"github_write_executed":false,"documentary_preflight":{"candidate_source_tree_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}},{"schema_version":"LF_CREATOR_CONTINUITY_BINDING_V1","execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","repository":"cristhianlujan/claude-persona-lf-patch","historical_parent_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","scope":"PREWRITE_EVIDENCE_ONLY","production_authorized":false,"promotion_authorized":false,"github_write_allowed":false,"candidate_tree":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","operation_revision_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","bound_by_execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000"},{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","status":"COMPLETED","operation_code":"ACTUALIZACION_DB_LF","target_type":"MIGRATION","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","target_path":"supabase/migrations/20261206220000_lf_profile_creation_continuity_binding_v1.sql","manifest":{"producer":"lf-migration-merge-train","pr":"9999","train_run_id":"47700000000","router_authority_receipt":{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","fingerprint_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}}},{"method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","run_id":"47700000000","workflow_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},"cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc",true,"CREATOR_CONTINUITY_QUALIFICATION_STALE"],["not_qualified",{"execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_type":"PERFIL","status":"IN_PROGRESS","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","created_by_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","manifest":{"production_authorized":false,"runtime_enabled":false,"promotion_authorized":false,"github_write_executed":false,"documentary_preflight":{"candidate_source_tree_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}},{"schema_version":"LF_CREATOR_CONTINUITY_BINDING_V1","execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","repository":"cristhianlujan/claude-persona-lf-patch","historical_parent_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","scope":"PREWRITE_EVIDENCE_ONLY","production_authorized":false,"promotion_authorized":false,"github_write_allowed":false,"candidate_tree":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","operation_revision_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","bound_by_execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000"},{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","status":"COMPLETED","operation_code":"ACTUALIZACION_DB_LF","target_type":"MIGRATION","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","target_path":"supabase/migrations/20261206220000_lf_profile_creation_continuity_binding_v1.sql","manifest":{"producer":"lf-migration-merge-train","pr":"9999","train_run_id":"47700000000","router_authority_receipt":{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","fingerprint_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}}},{"method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","run_id":"47700000000","workflow_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",false,"CREATOR_CONTINUITY_QUALIFICATION_STALE"],["write",{"execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_type":"PERFIL","status":"IN_PROGRESS","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","created_by_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","manifest":{"production_authorized":false,"runtime_enabled":false,"promotion_authorized":false,"github_write_executed":false,"documentary_preflight":{"candidate_source_tree_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}},{"schema_version":"LF_CREATOR_CONTINUITY_BINDING_V1","execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","repository":"cristhianlujan/claude-persona-lf-patch","historical_parent_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","scope":"PREWRITE_EVIDENCE_ONLY","production_authorized":false,"promotion_authorized":false,"github_write_allowed":true,"candidate_tree":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","operation_revision_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","bound_by_execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000"},{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","status":"COMPLETED","operation_code":"ACTUALIZACION_DB_LF","target_type":"MIGRATION","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","target_path":"supabase/migrations/20261206220000_lf_profile_creation_continuity_binding_v1.sql","manifest":{"producer":"lf-migration-merge-train","pr":"9999","train_run_id":"47700000000","router_authority_receipt":{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","fingerprint_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}}},{"method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","run_id":"47700000000","workflow_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",true,"CREATOR_CONTINUITY_BINDING_REQUIRED"],["wrong_tree",{"execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_type":"PERFIL","status":"IN_PROGRESS","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","created_by_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","manifest":{"production_authorized":false,"runtime_enabled":false,"promotion_authorized":false,"github_write_executed":false,"documentary_preflight":{"candidate_source_tree_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}},{"schema_version":"LF_CREATOR_CONTINUITY_BINDING_V1","execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","repository":"cristhianlujan/claude-persona-lf-patch","historical_parent_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","scope":"PREWRITE_EVIDENCE_ONLY","production_authorized":false,"promotion_authorized":false,"github_write_allowed":false,"candidate_tree":"cccccccccccccccccccccccccccccccccccccccc","operation_revision_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","bound_by_execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000"},{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","status":"COMPLETED","operation_code":"ACTUALIZACION_DB_LF","target_type":"MIGRATION","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","target_path":"supabase/migrations/20261206220000_lf_profile_creation_continuity_binding_v1.sql","manifest":{"producer":"lf-migration-merge-train","pr":"9999","train_run_id":"47700000000","router_authority_receipt":{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","fingerprint_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}}},{"method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","run_id":"47700000000","workflow_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",true,"CREATOR_CONTINUITY_BINDING_REQUIRED"]];
 for(const c of cases){eq(creatorContinuityBlockCode(c[1],c[2],c[3],c[4] as any,"cristhianlujan/claude-persona-lf-patch",c[5],c[6]),c[7]);}
 // Successor 003 is admitted only by its completed exact Train receipt and stored lineage.
 const [,baseChild,baseGrant,baseActor,identity,revision,qualified]=cases[0] as any[];
 const actorId="EXEC-DB-TRAIN-PR5354-20261207185300-R47896322204";
 const target="20261207185300_lf_profile_creation_continuity_binding_003_v1";
 const predecessor="EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261207-002";
 const eid="EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261207-003";
 const ledger="c".repeat(64);
 const child={...baseChild,execution_id:eid,created_by_execution_id:actorId,
   manifest:{...baseChild.manifest,supersedes_execution:predecessor,predecessor_ledger_sha256:ledger}};
 const grant={...baseGrant,execution_id:eid,historical_parent_execution_id:actorId,bound_by_execution_id:actorId,
   predecessor_execution_id:predecessor,predecessor_ledger_sha256:ledger,historical_step_approvals_transfer:false};
 const actor={...baseActor,execution_id:actorId,target_code:target,target_path:"supabase/migrations/"+target+".sql",
   manifest:{...baseActor.manifest,pr:"5354",train_run_id:"47896322204",
     router_authority_receipt:{...baseActor.manifest.router_authority_receipt,execution_id:actorId,target_code:target}}};
 const check=(c:any,g:any,a:any,q:unknown=qualified)=>creatorContinuityBlockCode(c,g,a,identity,"cristhianlujan/claude-persona-lf-patch",revision,q);
 eq(check(child,grant,actor),null);
 eq(check(child,{...grant,predecessor_execution_id:"other"},actor),"CREATOR_CONTINUITY_TRAIN_RECEIPT_INVALID");
 eq(check(child,{...grant,historical_step_approvals_transfer:true},actor),"CREATOR_CONTINUITY_TRAIN_RECEIPT_INVALID");
 eq(check(child,{...grant,predecessor_ledger_sha256:"d".repeat(64)},actor),"CREATOR_CONTINUITY_TRAIN_RECEIPT_INVALID");
 eq(check(child,grant,{...actor,status:"IN_PROGRESS"}),"CREATOR_CONTINUITY_TRAIN_RECEIPT_INVALID");
 eq(check(child,grant,{...actor,target_code:target.replace("_003_","_004_")}),"CREATOR_CONTINUITY_TRAIN_RECEIPT_INVALID");
 eq(check(child,grant,{...actor,manifest:{...actor.manifest,router_authority_receipt:{...actor.manifest.router_authority_receipt,target_code:"other"}}}),"CREATOR_CONTINUITY_TRAIN_RECEIPT_INVALID");
 eq(check(child,grant,actor,false),"CREATOR_CONTINUITY_QUALIFICATION_STALE");
 // The phase-4 catalogue migration may open one governed successor when its
 // operation revision changes. The previous ledger is linked, never copied.
 const phase4Target="20261208084521_lf_profile_creation_phase4_judges_v1";
 const phase4ActorId="EXEC-DB-TRAIN-PR5396-20261208084521-R47900000000";
 const successor={...child,execution_id:"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261208-004",created_by_execution_id:phase4ActorId,
   manifest:{...child.manifest,supersedes_execution:eid,predecessor_ledger_sha256:"d".repeat(64),
     historical_step_approvals_transfer:false}};
 const phase4Grant={...grant,execution_id:successor.execution_id,historical_parent_execution_id:phase4ActorId,
   bound_by_execution_id:phase4ActorId,predecessor_execution_id:eid,predecessor_ledger_sha256:"d".repeat(64)};
 const phase4Actor={...actor,execution_id:phase4ActorId,target_code:phase4Target,target_path:"supabase/migrations/"+phase4Target+".sql",
   manifest:{...actor.manifest,pr:"5396",train_run_id:"47900000000",
     router_authority_receipt:{...actor.manifest.router_authority_receipt,execution_id:phase4ActorId,target_code:phase4Target}}};
 eq(check(successor,phase4Grant,phase4Actor),null);
 eq(check(successor,{...phase4Grant,historical_step_approvals_transfer:true},phase4Actor),"CREATOR_CONTINUITY_TRAIN_RECEIPT_INVALID");
 eq(check(successor,{...phase4Grant,operation_revision_sha256:"e".repeat(64)},phase4Actor),"CREATOR_CONTINUITY_QUALIFICATION_STALE");
 eq(check({...successor,manifest:{...successor.manifest,historical_step_approvals_transfer:true}},phase4Grant,phase4Actor),"CREATOR_CONTINUITY_TRAIN_RECEIPT_INVALID");
 eq(check(successor,phase4Grant,{...phase4Actor,manifest:{...phase4Actor.manifest,pr:"5397"}}),"CREATOR_CONTINUITY_TRAIN_RECEIPT_INVALID");
 eq(check(successor,phase4Grant,{...phase4Actor,manifest:{...phase4Actor.manifest,pr:5396}}),null);
 eq(check(successor,phase4Grant,{...phase4Actor,manifest:{...phase4Actor.manifest,pr:5397}}),"CREATOR_CONTINUITY_TRAIN_RECEIPT_INVALID");
 eq(check(successor,phase4Grant,{...phase4Actor,manifest:{...phase4Actor.manifest,pr:"05396"}}),"CREATOR_CONTINUITY_TRAIN_RECEIPT_INVALID");
 eq(check(successor,phase4Grant,{...phase4Actor,manifest:{...phase4Actor.manifest,pr:[5396]}}),"CREATOR_CONTINUITY_TRAIN_RECEIPT_INVALID");
});

// Exact server projection fixture, deliberately not real native evidence.
function specializedFixtureRow(execution_id:string,step_id:string,evidence_ref:string,mode="valid"){
 const judge="FIXTURE_SPECIALIST_"+step_id.toUpperCase();
 return {execution_id,step_id,status:"STEP_CLEAN_PASS",evidence_ref,judge_code:judge,
   derived_by_judge:mode==="wrong-judge"?"FOREIGN":judge,judge_result:"STEP_CLEAN_PASS",
   derived_result:"STEP_CLEAN_PASS",recorder:"lf_record_creacion_perfil_step_v1"};
}
function specializedFixtureResult(execution_id:string,step_id:string){
 const judge="FIXTURE_SPECIALIST_"+step_id.toUpperCase();
 return {outcome:"STEP_RECORDED",status:"STEP_CLEAN_PASS",execution_id,operation_code:"CREACION_PERFIL_LF",
   step_id,mini_judge_code:judge,mini_judge_result:"STEP_CLEAN_PASS"};
}
// Exercise the existing batch handler, not merely its predicate. All I/O here is mocked.
Deno.test("creator continuity: direct pilot batch uses same contract/RPC/readback; no fictitious parent",async()=>{
 const f={"child":{"execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_type":"PERFIL","status":"IN_PROGRESS","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","created_by_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","manifest":{"production_authorized":false,"runtime_enabled":false,"promotion_authorized":false,"github_write_executed":false,"documentary_preflight":{"candidate_source_tree_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}}},"grant":{"schema_version":"LF_CREATOR_CONTINUITY_BINDING_V1","execution_id":"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261206-001","operation_code":"CREACION_PERFIL_LF","target_code":"PERFIL-PROCESS-ARCHITECT-LF","target_path":"profiles/process_architect","repository":"cristhianlujan/claude-persona-lf-patch","historical_parent_execution_id":"EXEC-DB-TRAIN-PR5113-20261206111500-R47643450579","caller_method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","scope":"PREWRITE_EVIDENCE_ONLY","production_authorized":false,"promotion_authorized":false,"github_write_allowed":false,"candidate_tree":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","operation_revision_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","bound_by_execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000"},"actor":{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","status":"COMPLETED","operation_code":"ACTUALIZACION_DB_LF","target_type":"MIGRATION","target_repo":"cristhianlujan/claude-persona-lf-patch","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","target_path":"supabase/migrations/20261206220000_lf_profile_creation_continuity_binding_v1.sql","manifest":{"producer":"lf-migration-merge-train","pr":"9999","train_run_id":"47700000000","router_authority_receipt":{"execution_id":"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000","target_code":"20261206220000_lf_profile_creation_continuity_binding_v1","fingerprint_sha256":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"}}},"identity":{"method":"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1","repository":"cristhianlujan/claude-persona-lf-patch","workflow_ref":"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main","run_id":"47700000000","workflow_sha":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},"revision":"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"};
 const contract=[
  {step_id:"init_execution",step_order:0,execution_order:null,required_evidence_keys:[]},
  {step_id:"operational_evidence_pack_check",step_order:16,execution_order:160,required_evidence_keys:["required_files"]},
  {step_id:"pre_write_execution_binding_gate",step_order:30,execution_order:320,required_evidence_keys:[]},
  {step_id:"github_write",step_order:24,execution_order:330,required_evidence_keys:[]},
  {step_id:"github_readback",step_order:25,execution_order:340,required_evidence_keys:[]},
  {step_id:"close",step_order:28,execution_order:370,required_evidence_keys:[]}
 ];
 for(const mode of ["accepted","historical","repairable","missing-judgment","wrong-judge","missing-binding","write-gate","qualification-stale","qualification-read-error","pin-missing","pin-mismatch"]){
  const calls:string[]=[];let recorded=false;
  const child={...f.child,manifest:{...f.child.manifest,...(mode==="missing-binding"?{}:{creator_continuity_binding:f.grant})}};
  const leases:any[]=[],releases:any[]=[];
  const fetchFn=async(input:string|URL|Request,init?:RequestInit)=>{
   const url=String(input);calls.push(url);
   let out:unknown;
   if(url.includes("lf_operation_execution?"))out=url.includes(f.actor.execution_id)?[f.actor]:[child];
   else if(url.endsWith("/lf_operation_revision_sha256_v1"))throw Error("LIVE_REVISION_MUST_NOT_BE_READ");
   else if(url.endsWith("/lf_creator_pinned_revision_read_v1")){
    const q=JSON.parse(String(init?.body));eq(q.p_execution_id,f.child.execution_id);
    out=mode==="pin-missing"?null:mode==="pin-mismatch"?"d".repeat(64):f.revision;
   }
   else if(url.endsWith("/lf_profile_continuity_qualification_read_v1")){
    const q=JSON.parse(String(init?.body));eq(q.p_execution_id,f.child.execution_id);eq(q.p_revision_sha256,mode==="pin-mismatch"?"d".repeat(64):f.revision);
    if(mode==="qualification-read-error")return new Response("{}",{status:403});
    out=mode!=="qualification-stale";
   }
   else if(url.includes("lf_operation_step_contracts?")){eq(url.includes("operation_code=eq.CREACION_PERFIL_LF"),true);out=contract;}
   else if(/\/lf_creator_record_step_leased_v1$/.test(url)){
    const payload=JSON.parse(String(init?.body));eq(payload.p_execution_id,f.child.execution_id);eq(payload.p_actor_execution_id,f.child.execution_id);
    eq(payload.p_step_id,"operational_evidence_pack_check");recorded=true;
    out=mode==="repairable"?{outcome:"RETURN_TO_ROUTER",status:"RETURN_TO_WORKER_FOR_SELF_REPAIR",execution_id:f.child.execution_id,step_id:payload.p_step_id,code:"FIXTURE_REPAIR"}:specializedFixtureResult(f.child.execution_id,payload.p_step_id);
   }else if(url.includes("lf_operation_execution_steps?"))out=recorded?(url.includes("judge_code:")?(mode==="missing-judgment"?[]:[specializedFixtureRow(f.child.execution_id,"operational_evidence_pack_check","fixture://only",mode)]):[{step_id:"operational_evidence_pack_check",status:"STEP_CLEAN_PASS"}]):[];
   else if(url.endsWith("/fn_lf_operation_acquire_lease_v1")){const q=JSON.parse(String(init?.body));leases.push(q);out={result:"LEASE_ACQUIRED",execution_id:q.p_execution_id,lease_owner:q.p_lease_owner,lease_fence:1};}
   else if(url.endsWith("/fn_lf_operation_release_lease_v1")){releases.push(JSON.parse(String(init?.body)));out={result:"LEASE_RELEASED"};}
   else throw Error("UNEXPECTED_URL "+url);
   return new Response(JSON.stringify(out),{status:200});
  };
  const response=await handleProfileContinuation("profile_native_creator_step_batch_v1",{
   execution_id:f.child.execution_id,steps:[{step_id:mode==="write-gate"?"pre_write_execution_binding_gate":"operational_evidence_pack_check",evidence_ref:"fixture://only",evidence_payload:{required_files:["fixture.md"]}}]
  },{...config,repository:f.child.target_repo},fetchFn,f.identity.workflow_sha,f.identity);
  const out=await response.json();
  eq(calls.filter(url=>url.endsWith("/lf_operation_revision_sha256_v1")).length,0);
  if(mode==="historical")eq(calls.filter(url=>url.endsWith("/lf_creator_pinned_revision_read_v1")).length,1);
  if(mode==="accepted"||mode==="historical"){eq(response.status,200);eq(out.outcome,"CREATOR_STEP_BATCH_RECORDED");eq(out.steps_recorded,1);eq(recorded,true);eq(out.next_step,"pre_write_execution_binding_gate");eq(out.continuation_disposition,"CONTINUE");eq(out.cursor_source,"CANONICAL_STEP_LEDGER_READBACK");eq(out.child_completed,false);eq(out.specialized_judgment_readbacks[0].judge_code,"FIXTURE_SPECIALIST_OPERATIONAL_EVIDENCE_PACK_CHECK");eq(out.specialized_judgment_readback_required,true);}
  else if(mode==="missing-judgment"||mode==="wrong-judge"){eq(response.status,409);eq(recorded,true);eq(out.code,"CREATOR_SPECIALIZED_JUDGMENT_READBACK_REQUIRED");eq(out.retry_allowed,false);eq(out.next_step,null);}
  else if(mode==="repairable"){eq(response.status,409);eq(out.continuation_disposition,"RETURN_TO_WORKER_FOR_SELF_REPAIR");eq(out.next_step,"operational_evidence_pack_check");eq(out.ledger_readback_required,true);eq(out.child_completed,false);}
  else{eq(response.status,mode==="qualification-read-error"||mode==="pin-missing"?502:403);eq(recorded,false);eq(out.code,mode==="missing-binding"?"CREATOR_CONTINUITY_BINDING_REQUIRED":mode==="qualification-stale"||mode==="pin-mismatch"?"CREATOR_CONTINUITY_QUALIFICATION_STALE":mode==="qualification-read-error"||mode==="pin-missing"?"CREATOR_CONTINUITY_QUALIFICATION_READ_FAILED":"CREATOR_CONTINUITY_WRITE_GATE_SEPARATE_AUTHORITY_REQUIRED");}
  if(mode==="qualification-stale"||mode==="pin-mismatch"){eq(out.recovery.recovery_route,"LF_SKILL_OPEN_SUCCESSOR_EXECUTION");eq(out.recovery.predecessor_execution_id,child.execution_id);eq(out.recovery.historical_step_approvals_transfer,false);
   eq(out.recovery.successor_request===null?out.recovery.successor_request_missing.length>0:out.recovery.successor_request.skill_code==="LF_SKILL_OPEN_SUCCESSOR_EXECUTION",true);}
 }
});

// Adaptive Harness pilot on the native continuation path: same module and database authority as run-creacion-perfil-lf.
Deno.test("creator continuity: harness reuse claim is rebuilt from the current candidate and judged anew",async()=>{
 const child={execution_id:"EXEC-LF-5082-PROCESS-ARCHITECT-CREATE-20261209-006",operation_code:"CREACION_PERFIL_LF",target_type:"PERFIL",status:"IN_PROGRESS",
  target_repo:"cristhianlujan/claude-persona-lf-patch",target_code:"PERFIL-PROCESS-ARCHITECT-LF",target_path:"profiles/process_architect",
  created_by_execution_id:"EXEC-DB-TRAIN-PR9999-20261206220000-R47700000000",manifest:{}};
 const grant={schema_version:"LF_CREATOR_CONTINUITY_BINDING_V1",execution_id:child.execution_id,operation_code:"CREACION_PERFIL_LF",target_code:child.target_code,
  target_path:child.target_path,repository:child.target_repo,historical_parent_execution_id:child.created_by_execution_id,
  caller_method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",
  workflow_ref:"cristhianlujan/claude-persona-lf-patch/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main",
  scope:"PREWRITE_EVIDENCE_ONLY",production_authorized:false,promotion_authorized:false,github_write_allowed:false,
  candidate_tree:"a".repeat(40),operation_revision_sha256:"b".repeat(64),bound_by_execution_id:child.created_by_execution_id};
 child.manifest={production_authorized:false,runtime_enabled:false,promotion_authorized:false,github_write_executed:false,
  documentary_preflight:{candidate_source_tree_sha:grant.candidate_tree},creator_continuity_binding:grant} as any;
 const actor={execution_id:child.created_by_execution_id,status:"COMPLETED",operation_code:"ACTUALIZACION_DB_LF",target_type:"MIGRATION",
  target_repo:child.target_repo,target_code:"20261206220000_lf_profile_creation_continuity_binding_v1",
  target_path:"supabase/migrations/20261206220000_lf_profile_creation_continuity_binding_v1.sql",
  manifest:{producer:"lf-migration-merge-train",pr:"9999",train_run_id:"47700000000",router_authority_receipt:{execution_id:child.created_by_execution_id,
   target_code:"20261206220000_lf_profile_creation_continuity_binding_v1",fingerprint_sha256:"b".repeat(64)}}};
 const identity={method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",repository:child.target_repo,workflow_ref:grant.workflow_ref,
  run_id:"47700000000",workflow_sha:"a".repeat(40)};
 const contract=[
  {step_id:"init_execution",step_order:0,execution_order:null,required_evidence_keys:[]},
  {step_id:"intake",step_order:1,execution_order:10,required_evidence_keys:["intake_minimo","step_result","blocking_codes"]},
  {step_id:"pre_write_execution_binding_gate",step_order:30,execution_order:320,required_evidence_keys:[]},
  {step_id:"github_write",step_order:24,execution_order:330,required_evidence_keys:[]},
  {step_id:"github_readback",step_order:25,execution_order:340,required_evidence_keys:[]},
  {step_id:"close",step_order:28,execution_order:370,required_evidence_keys:[]}
 ];
 const claim={source_attempt_id:7,build_sha256:"c".repeat(64),artifact_sha256:"d".repeat(64)};
 const artifact={intake_minimo:{target_code:child.target_code,successor_execution_id:child.execution_id}};
 const judge={assertions_checked:["pass_condition_met"],blocking_codes:[]};
 for(const mode of ["reuse","stale-claim","extra-key","fresh","lookup-down","lease-held","typed-invalid"]){
  let sent:any=null;
  const leases:any[]=[],releases:any[]=[];
  const fetchFn=async(input:string|URL|Request,init?:RequestInit)=>{
   const url=String(input);let out:unknown;
   if(url.includes("lf_operation_execution?"))out=url.includes(actor.execution_id)?[actor]:[child];
   else if(url.endsWith("/lf_creator_pinned_revision_read_v1"))out=grant.operation_revision_sha256;
   else if(url.endsWith("/lf_profile_continuity_qualification_read_v1"))out=true;
   else if(url.includes("lf_operation_step_contracts?"))out=contract;
   else if(url.endsWith("/lf_harness_reuse_candidate_v1")){
    if(mode==="lookup-down")return new Response("{}",{status:500});
    const q=JSON.parse(String(init?.body));eq(q.p_execution_id,child.execution_id);
    out=q.p_step_id==="intake"?{status:"CANDIDATE",judge_required:true,claim,source_execution_id:"EXEC-PRIOR",evidence_payload:artifact}:
     {status:"NO_CANDIDATE",reason:"STEP_NEVER_REUSED"};
   }
   else if(/\/lf_creator_record_step_leased_v1$/.test(url)){sent=JSON.parse(String(init?.body));out=mode==="typed-invalid"?
    {outcome:"BLOCKED",code:"HARNESS_TYPED_EVIDENCE_INVALID",step_id:sent.p_step_id,write_executed:false,harness_durable:{admitted:false,
     code:"HARNESS_TYPED_EVIDENCE_INVALID",contract_source:"PINNED_REVISION",typed_check:{valid:false,errors:[
      {code:"PRIMARY_EVIDENCE_NOT_STRUCTURED",path:"$.intake_minimo",expected:"object|array",observed:"boolean"},
      {code:"ENVELOPE_TYPE",path:"$.blocking_codes[0]",expected:"string",observed:"number"}]}}}:
    specializedFixtureResult(child.execution_id,sent.p_step_id);}
   else if(url.includes("lf_operation_execution_steps?"))out=sent?[url.includes("judge_code:")?specializedFixtureRow(child.execution_id,"intake",sent.p_evidence_ref):{step_id:"intake",status:"STEP_CLEAN_PASS"}]:[];
   else if(url.endsWith("/fn_lf_operation_acquire_lease_v1")){const q=JSON.parse(String(init?.body));leases.push(q);out=mode==="lease-held"?{result:"BLOCKED",code:"LEASE_HELD",lease_owner:"edge:run-creacion-perfil-lf:other",lease_fence:7}:{result:"LEASE_ACQUIRED",execution_id:q.p_execution_id,lease_owner:q.p_lease_owner,lease_fence:1};}
   else if(url.endsWith("/fn_lf_operation_release_lease_v1")){releases.push(JSON.parse(String(init?.body)));out={result:"LEASE_RELEASED"};}
   else if(url.endsWith("/lf_harness_recovery_plan_v1")){
    if(mode==="lookup-down")return new Response("{}",{status:500});
    out={schema_version:"LF_HARNESS_RECOVERY_PLAN_V1",execution_id:JSON.parse(String(init?.body)).p_execution_id,status:"PLANNED",
     recovery_action:"CONTINUE_SAME_EXECUTION",revision_state:"CURRENT",cursor:"duplicate_check",summary:{DONE:1,RERUN_ALWAYS:1},rebuild_steps:[],
     steps:[{step_id:"intake",decision:"DONE"},{step_id:"duplicate_check",decision:"RERUN_ALWAYS",reasons:["FACET_RERUN_REQUIRED"],source_execution_id:"EXEC-PRIOR"}]};
   }
   else if(url.endsWith("/lf_harness_context_index_v1")){
    if(mode==="lookup-down")return new Response("{}",{status:500});
    const q=JSON.parse(String(init?.body));
    out={schema_version:"LF_HARNESS_CONTEXT_INDEX_V1",status:"OK",execution_id:q.p_execution_id,for_step_id:q.p_for_step_id,
     entries:[{step_id:"intake",artifact_sha256:"e".repeat(64),bytes:10,keys:[{key:"intake_minimo",type:"object",bytes:10}]}],suggested_reads:["intake"],reads_logged:[]};
   }
   else throw Error("UNEXPECTED_URL "+url);
   return new Response(JSON.stringify(out),{status:200});
  };
  const payload=mode==="typed-invalid"?{...judge,intake_minimo:true,blocking_codes:[1]}:mode==="fresh"||mode==="lookup-down"?{...artifact,...judge,harness_telemetry:{worker:{tokens_out:900,model_calls:1}}}:
   {...judge,harness_reuse_claim:mode==="stale-claim"?{...claim,source_attempt_id:8}:claim,
    harness_telemetry:{judge:{tokens_out:120,model_calls:1}},...(mode==="extra-key"?{intake_minimo:{forged:true}}:{})};
  const response=await handleProfileContinuation("profile_native_creator_step_batch_v1",{execution_id:child.execution_id,
   steps:[{step_id:"intake",evidence_ref:"native://intake",evidence_payload:payload}]},{...config,repository:child.target_repo},fetchFn,identity.workflow_sha,identity);
  const out=await response.json();
  if(mode==="lease-held"){
   eq([response.status,out.code,out.lease_holder,out.steps_recorded,out.write_executed],[409,"CREATOR_EXECUTION_LEASE_HELD","edge:run-creacion-perfil-lf:other",0,false]);
   eq(sent,null);eq(releases.length,0);continue;
  }
  if(mode==="typed-invalid"){
   // Capability 6: the leased admission refuses the malformed submission against the pinned contract; nothing is
   // recorded, the lease is released and the worker repairs the same step.
   eq([response.status,out.code,out.next_step,out.continuation_disposition,out.write_executed],[422,"HARNESS_TYPED_EVIDENCE_INVALID","intake","RETURN_TO_WORKER_FOR_SELF_REPAIR",false]);
   eq(out.typed_check.errors.map((e:any)=>e.code),["PRIMARY_EVIDENCE_NOT_STRUCTURED","ENVELOPE_TYPE"]);eq(out.typed_check.contract_source,"PINNED_REVISION");
   eq(sent.p_step_id,"intake");eq(releases.length,1);continue;
  }
  if(mode==="stale-claim"||mode==="extra-key"){
   eq(response.status,409);eq(sent,null);eq(releases.length,leases.length);
   eq(out.code,mode==="stale-claim"?"HARNESS_REUSE_CLAIM_NOT_CURRENT":"HARNESS_REUSE_JUDGE_EVIDENCE_REQUIRED");continue;
  }
  eq([response.status,out.code??null],[200,null]);eq(out.outcome,"CREATOR_STEP_BATCH_RECORDED");
  const ev=sent.p_evidence_payload;
  eq(ev.step_result,"PENDING_SERVER_JUDGE");eq(ev.assertions_checked,["pass_condition_met"]);
  eq([sent.p_lease_owner,sent.p_lease_fence],["edge:native-continuation:47700000000",1]);eq(leases.length,1);eq(releases.length,1);eq(releases[0].p_lease_fence,1);
  if(mode==="reuse"){
   eq(ev.harness_reuse,claim);eq(ev.intake_minimo,artifact.intake_minimo);
   eq(ev.harness_telemetry.reused,true);eq(ev.harness_telemetry.worker,{model_calls:0,tokens_out:0});eq(ev.harness_telemetry.judge,{tokens_out:120,model_calls:1});
   eq(ev.harness_telemetry.telemetry_source,"AGENT_REPORTED_AND_EDGE_OBSERVED");
   eq(out.next_step_reuse_candidate,{status:"NO_CANDIDATE",reason:"STEP_NEVER_REUSED",in_pilot_scope:true});
   // Capability 5: the compact recovery plan tells the agent where to resume; prior executions are not exposed.
   eq(out.recovery_plan.cursor,"duplicate_check");eq(out.recovery_plan.pending_steps,[{step_id:"duplicate_check",decision:"RERUN_ALWAYS",reasons:["FACET_RERUN_REQUIRED"],
     execute:{action:"profile_native_creator_step_batch_v1",mode:"RERUN_AND_SUBMIT",step_id:"duplicate_check",judge_evidence_required:true,
      request:{schema_version:"LF_PROFILE_NATIVE_CREATOR_STEP_BATCH_REQUEST_V1",execution_id:child.execution_id,
       steps:[{step_id:"duplicate_check",evidence_ref:null,evidence_payload:{}}]},request_label:"lf-profile-resume-governed",
      fill:["steps[0].evidence_ref","steps[0].evidence_payload: built evidence and judge evidence of this execution"]}}]);
   eq(JSON.stringify(out.recovery_plan).includes("EXEC-PRIOR"),false);eq(out.recovery_plan.approvals_transferred,false);
   // Capability 7: index first for the next step.
   eq(out.next_step_context_index.for_step_id,out.next_step);eq(out.next_step_context_index.suggested_reads,["intake"]);
  }else if(mode==="fresh"){
   eq(ev.harness_reuse,undefined);eq(ev.harness_telemetry.reused,false);eq(ev.harness_telemetry.worker,{tokens_out:900,model_calls:1});
  }else{
   // A failed lookup never blocks a fresh build and adds nothing.
   eq(ev.harness_telemetry,{worker:{tokens_out:900,model_calls:1}});eq(out.next_step_reuse_candidate,undefined);eq(out.recovery_plan,undefined);eq(out.next_step_context_index,undefined);
  }
 }
});

Deno.test("skill post60: Creator QA requires actual job and exact PR/head, preserves legacy S26",async()=>{
 for(const [mode,fault,expected] of [
   ["creator","","OK"],
   ["creator","s26","SKILL_POST60_PROFILE_CREATOR_QA_BINDING_REQUIRED"],
   ["creator","stale","SKILL_POST60_PROFILE_CREATOR_QA_BINDING_REQUIRED"],
   ["creator","wrong_pr","SKILL_POST60_PROFILE_CREATOR_QA_BINDING_REQUIRED"],
   ["creator","skipped","SKILL_POST60_PROFILE_CREATOR_QA_JOB_REQUIRED"],
   ["creator","step","SKILL_POST60_PROFILE_CREATOR_QA_JOB_REQUIRED"],
   ["legacy","","OK"],
   ["example","","OK"],
   ["example","s26","SKILL_POST60_EXAMPLE_QA_BINDING_REQUIRED"],
   ["example","stale","SKILL_POST60_EXAMPLE_QA_BINDING_REQUIRED"],
   ["example","wrong_pr","SKILL_POST60_EXAMPLE_QA_BINDING_REQUIRED"],
   ["example","path","SKILL_POST60_EXAMPLE_QA_BINDING_REQUIRED"],
   ["example","repo","SKILL_POST60_EXAMPLE_QA_BINDING_REQUIRED"],
   ["example","scope","SKILL_POST60_EXAMPLE_QA_BINDING_REQUIRED"],
   ["example","workflow_drift","SKILL_POST60_EXAMPLE_QA_SOURCE_REQUIRED"],
   ["example","skipped","SKILL_POST60_EXAMPLE_QA_JOB_REQUIRED"],
   ["example","step","SKILL_POST60_EXAMPLE_QA_JOB_REQUIRED"],
   ["example","job","SKILL_POST60_EXAMPLE_QA_JOB_REQUIRED"],
   ["example","job_head","SKILL_POST60_EXAMPLE_QA_JOB_REQUIRED"],
 ]){
   const n=await post60Mock(false,mode,fault);
   n.ledger.push({step_id:"github_write",status:"STEP_PASS_WITH_EVIDENCE"},{step_id:"github_readback",status:"STEP_PASS_WITH_EVIDENCE"});
   const r=await handleProfileContinuation(PROFILE_SKILL_STEP_BATCH_ACTION,{
     execution_id:id,child_execution_id:skillChildId,
     steps:[{step_id:"deterministic_validation",evidence_ref:"qa:fixture",evidence_payload:{
       pr_number:3746,pase_run_id:1001,test_run_id:1002,validator_result:"fixture",malformed_input_result:"fixture",negative_regressions:["fixture"],blocking_codes:[]
     }}]
   },config,n.fetchFn,sha,callerId);
   const b=await r.json();
   if(expected==="OK"){eq(r.status,200);eq(b.steps_recorded,1);}
   else{eq(r.status,409);eq(b.code,expected);}
   eq(n.calls.filter(c=>c.url.endsWith("/lf_record_operation_step_core_v1")).length,expected==="OK"?1:0);
 }
});

Deno.test("profile update: reproduces Step40 exclusion and uses existing governed opener", async () => {
  const n=skillNetwork(updateParent,{status:200,body:updateChild});
  const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{
    execution_id:id,skill_code:"PROFILE_UPDATE_APPLY",
    input:{target_code:updateProfileCode,target_path:updateParent.target_path},
  },config,n.fetchFn,sha,updateCaller);
  eq(out.status,200);eq((await out.json()).result,updateChild);
  eq(n.calls.some(c=>c.url.endsWith("/lf_profile_skill_invoke_selected_v1")),false);
  eq(n.calls.filter(c=>c.url.endsWith("/lf_skill_invoke_v1")).length,1);
});

Deno.test("profile update: server authorization and self-update denials remain authoritative", async () => {
  for(const code of ["SKILL_BUSINESS_POLICY_NOT_AUTHORIZED","SKILL_NOT_AUTHORIZED_FOR_PROFILE","SELF_UPDATE_REQUIRES_HUMAN_APPROVAL","SKILL_TARGET_NOT_OWNED_BY_PROFILE"]) {
    const n=skillNetwork(updateParent,{status:200,body:{status:"BLOCKED",blocking_code:code}});
    const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{
      execution_id:id,skill_code:"PROFILE_UPDATE_APPLY",input:{target_code:updateProfileCode,target_path:updateParent.target_path},
    },config,n.fetchFn,sha,updateCaller);
    eq(out.status,409);eq((await out.json()).code,code);
    eq(n.calls.filter(c=>c.url.endsWith("/lf_skill_invoke_v1")).length,1);
  }
});

Deno.test("profile update: reject semantic write ticket and invalid child receipts", async () => {
  for(const field of ["skill_selection_decision","skill_semantic_decision"]) {
    const n=skillNetwork(updateParent);
    const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{
      execution_id:id,skill_code:"PROFILE_UPDATE_APPLY",input:skillInput,[field]:{},
    },config,n.fetchFn,sha,updateCaller);
    eq(out.status,400);eq((await out.json()).code,"PROFILE_UPDATE_NO_SEMANTIC_WRITE_SELECTION");
    eq(usedSkillInvoker(n),false);
  }
  for(const body of [{...updateChild,child_execution_id:"EXEC-SKILL-FFFFFFFFFFFFFFFF"},{...updateChild,effect_verified:true},{status:"CHILD_OPENED",child_execution_id:updateChild.child_execution_id}]) {
    const n=skillNetwork(updateParent,{status:200,body});
    const out=await handleProfileContinuation(PROFILE_SKILL_INVOKE_ACTION,{
      execution_id:id,skill_code:"PROFILE_UPDATE_APPLY",input:skillInput,
    },config,n.fetchFn,sha,updateCaller);
    eq(out.status,409);eq((await out.json()).code,"PROFILE_UPDATE_CHILD_READBACK_INVALID");
  }
});

Deno.test("Skill Creator cursor resumes first unclean ledger step, not last submitted",()=>{
 const plan=["router","operational_source","canonical_design","pre_write_execution_binding_gate","github_write","github_readback","contract_judge","close"];
 const clean=(step_id:string)=>({step_id,status:"STEP_CLEAN_PASS"});
 eq(resolveSkillCreationCursor(plan,[clean("router"),clean("canonical_design")]),"operational_source");
 eq(resolveSkillCreationCursor(plan,[clean("router"),{step_id:"operational_source",status:"RETURN_TO_WORKER_FOR_SELF_REPAIR"}]),"operational_source");
 eq(resolveSkillCreationCursor(plan,plan.slice(0,4).map(clean)),"github_write_SEPARATE_GOVERNED_GATE");
 eq(resolveSkillCreationCursor(plan,[clean("router"),clean("router")]),null);
 eq(resolveSkillCreationCursor(plan,plan.map(clean)),null);
});

Deno.test("effect skill QA: trusted exact workflow, target/hash, job and completed steps",async()=>{
 const expected="d".repeat(64),runHead="b".repeat(40),mainHead="a".repeat(40),workflowSha="c".repeat(40);
 const baseRun={name:"SALY Creative Order PG17 (isolated)",path:".github/workflows/saly-creative-order-create-pg17.yml",
  event:"pull_request",status:"completed",conclusion:"success",head_sha:runHead,head_repository:{full_name:repo},run_attempt:1};
 for(const target of ["ACT-0043","LF_JUDGE_UPDATER"]){
  for(const fault of ["none","untrusted_workflow","wrong_hash","wrong_target","skipped","step","wrong_head","duplicate","wrong_repo","wrong_event"]){
   const run={...baseRun,head_repository:{full_name:fault==="wrong_repo"?"other/repo":repo},
    event:fault==="wrong_event"?"push":"pull_request"};
   const fetchFn=async(input:string|URL|Request)=>{
    const url=String(input);
    const job={name:"LF effect SKILL QA "+(fault==="wrong_target"?"OTHER":target)+" "+(fault==="wrong_hash"?"0".repeat(64):expected),
      head_sha:fault==="wrong_head"?mainHead:runHead,run_id:1002,status:"completed",conclusion:fault==="skipped"?"skipped":"success",
      steps:["Verify frozen skill source and baseline","Exercise source-bound effect regressions"].map((name,i)=>({name,status:"completed",conclusion:fault==="step"&&i===1?"skipped":"success"}))};
    const data=url.includes("/git/ref/heads/main")?{object:{sha:mainHead}}:
       url.includes("/contents/")?{sha:fault==="untrusted_workflow"&&url.endsWith(runHead)?"e".repeat(40):workflowSha}:
       url.includes("/jobs?")?{jobs:fault==="duplicate"?[job,job]:[job]}:{};
    return new Response(JSON.stringify(data),{status:200});
   };
   eq(await verifyEffectSkillSourceQa(fetchFn,repo,1002,run,target,expected),fault==="none");
  }
 }
});

Deno.test("successor: deterministic identity and overflow",()=>{
 eq(deriveSuccessorId("EXEC-FIXTURE-ALPHA-004"),"EXEC-FIXTURE-ALPHA-005");
 eq(deriveSuccessorId("EXEC-SKILL-AAAAAAAAAAAAAAAA"),"EXEC-SKILL-AAAAAAAAAAAAAAAA-001");
 eq(deriveSuccessorId("EXEC-FIXTURE-999"),null);
 eq(deriveSuccessorId("EXEC-BAD"),null);
});
Deno.test("successor: exact candidate and predecessor-bound main proof, fail closed",async()=>{
 const p="EXEC-FIXTURE-ALPHA-004",branch="lf/candidate/fixture";
 const input={predecessor_execution_id:p,candidate:{branch,commit_sha:"1".repeat(40),tree:"2".repeat(40)},reason:"fixture"};
 const identity={method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",repository:repo,workflow_ref:oidc.workflow_ref,run_id:"12345",workflow_sha:sha};
 for(const mode of ["positive","superseded","wrong-tree","truncated","wrong-main","drift","bad-parent","bad-identity","forged-input"]){
  let refReads=0, calls=0;
  const h=(x:string)=>x.repeat(40);
  const tree=(id:string,entries:unknown[])=>({sha:h(id),truncated:mode==="truncated"&&id==="5",tree:entries});
  const ent=(name:string,id:string)=>({path:name,mode:"040000",type:"tree",sha:h(id)});
  const fetchFn=async(url:string|URL|Request)=>{
   calls++;const u=String(url);let data:unknown;
   if(u.includes("/rest/v1/lf_operation_execution?"))data=[{execution_id:p,operation_code:"CREACION_PERFIL_LF",status:mode==="superseded"?"SUPERSEDED":"IN_PROGRESS",target_type:"PERFIL",target_code:"PERFIL-FIXTURE-ALPHA-LF",target_repo:repo,target_path:"profiles/alpha",manifest:{production_authorized:false,runtime_enabled:false,promotion_authorized:false,github_write_executed:mode==="bad-parent",runtime_write_executed:false,automatic_impact_authorized:false,documentary_preflight:{profile_source_tree_sha:h("9")}}}];
   else if(u.endsWith("/git/ref/heads/main"))data={ref:"refs/heads/main",object:{type:"commit",sha:mode==="drift"&&refReads++>0?h("a"):h("3")}};
   else if(u.endsWith("/git/ref/heads/"+branch))data={ref:"refs/heads/"+branch,object:{type:"commit",sha:h("1")}};
   else if(u.endsWith("/git/commits/"+h("1")))data={sha:h("1"),tree:{sha:h("5")}};
   else if(u.endsWith("/git/commits/"+h("3")))data={sha:h("3"),tree:{sha:h("7")}};
   else if(u.endsWith("/git/trees/"+h("5")))data=tree("5",[ent("profiles","6")]);
   else if(u.endsWith("/git/trees/"+h("6")))data=tree("6",[ent("alpha",mode==="wrong-tree"?"f":"2")]);
   else if(u.endsWith("/git/trees/"+h("7")))data=tree("7",[ent("profiles","8")]);
   else if(u.endsWith("/git/trees/"+h("8")))data=tree("8",[ent("alpha",mode==="wrong-main"?"f":"9")]);
   else throw Error("UNEXPECTED_URL "+u);
   return new Response(JSON.stringify(data),{status:200});
  };
  const r=await trustedSuccessorContext(config,fetchFn,mode==="forged-input"?{...input,_trusted:{}}:input,mode==="bad-identity"?undefined:identity);
  if(mode==="positive"||mode==="superseded"){eq(r.error,undefined);eq(r.context?.target_path,"profiles/alpha");eq((r.context?.candidate_proof as Record<string,unknown>)?.tree,h("2"));}
  else {eq(!!r.error,true);eq(r.context,undefined);if(["bad-identity","forged-input"].includes(mode))eq(calls,0);}
 }
});

Deno.test("successor replay: governed Reparador binding reaches real recorder; legacy Train path unchanged",async()=>{
 const parent="EXEC-PROFILE-GATE2-AAAAAAAAAAAAAAAAAAAAAAAA",prior="EXEC-FIXTURE-ALPHA-004",childId="EXEC-FIXTURE-ALPHA-005";
 const rev="b".repeat(64),tree="a".repeat(40),ledger="d".repeat(64),run="RUN-AAAAAAAAAAAAAAAAAAAA";
 const actor={execution_id:parent,status:"IN_PROGRESS",operation_code:"EJECUCION_PERFIL_LF",target_type:"PERFIL",target_code:"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF",manifest:{read_only:true,no_write:true,governed_repair_write:false,promotion_allowed:false,router_profile_handoff:{profile_code:"PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF",channel:"PROGRAMACION",business:"LF",router_authorization_receipt:{profile_execution_allowed:true,effect_authority:false}}}};
 const grant={schema_version:"LF_CREATOR_CONTINUITY_BINDING_V1",source_kind:"GOVERNED_SUCCESSOR_SKILL",execution_id:childId,operation_code:"CREACION_PERFIL_LF",target_code:"PERFIL-FIXTURE-ALPHA-LF",target_path:"profiles/alpha",repository:repo,historical_parent_execution_id:parent,bound_by_execution_id:parent,caller_method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",workflow_ref:oidc.workflow_ref,scope:"PREWRITE_EVIDENCE_ONLY",production_authorized:false,promotion_authorized:false,github_write_allowed:false,candidate_tree:tree,operation_revision_sha256:rev,predecessor_execution_id:prior,predecessor_ledger_sha256:ledger,historical_step_approvals_transfer:false,skill_run_id:run};
 const child={execution_id:childId,operation_code:"CREACION_PERFIL_LF",target_type:"PERFIL",target_code:grant.target_code,target_path:grant.target_path,target_repo:repo,status:"IN_PROGRESS",created_by_execution_id:parent,manifest:{governed_caller_method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1",caller_repository:repo,caller_workflow_ref:oidc.workflow_ref,production_authorized:false,runtime_enabled:false,promotion_authorized:false,github_write_executed:false,documentary_preflight:{candidate_source_tree_sha:tree},supersedes_execution:prior,predecessor_ledger_sha256:ledger,historical_step_approvals_transfer:false,profile_handoff:{source_execution_id:parent,skill_run_id:run},creator_continuity_binding:grant}};
 const identity={method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",repository:repo,workflow_ref:oidc.workflow_ref,run_id:"12345",workflow_sha:sha};
 const contracts=[{step_id:"init_execution",step_order:0,execution_order:null,required_evidence_keys:[]},{step_id:"operational_evidence_pack_check",step_order:16,execution_order:160,required_evidence_keys:["required_files"]},{step_id:"pre_write_execution_binding_gate",step_order:30,execution_order:320,required_evidence_keys:[]},{step_id:"github_write",step_order:24,execution_order:330,required_evidence_keys:[]},{step_id:"github_readback",step_order:25,execution_order:340,required_evidence_keys:[]},{step_id:"close",step_order:28,execution_order:370,required_evidence_keys:[]}];
 for(const mode of ["valid","wrong-actor","wrong-business","transfer","stale","write","admission-unavailable"]){
   let actorRead=false,recorded=false,decides=0,admissions=0,transitions=0;
   const testedActor=mode==="wrong-actor"?{...actor,operation_code:"ACTUALIZACION_DB_LF"}:mode==="wrong-business"?{...actor,manifest:{...actor.manifest,router_profile_handoff:{...actor.manifest.router_profile_handoff,business:"SALY"}}}:actor;
   const testedChild=mode==="transfer"?{...child,manifest:{...child.manifest,historical_step_approvals_transfer:true}}:child;
   const leases:any[]=[],releases:any[]=[];
   const fetchFn=async(input:string|URL|Request,init?:RequestInit)=>{
     const url=String(input);let out:unknown;
     if(url.includes("lf_operation_execution?")){
       if(url.includes(parent)){actorRead=true;out=[testedActor];}else out=[testedChild];
     }else if(url.endsWith("/lf_creator_pinned_revision_read_v1"))out=rev;
     else if(url.endsWith("/lf_profile_continuity_qualification_read_v1"))out=mode!=="stale";
     else if(url.endsWith("/lf_execution_continuation_decide_v1")){decides++;out=decides===1?{decision:"ADMIT_REQUIRED"}:{decision:"SAME_EXECUTION"};}
     else if(url.endsWith("/lf_execution_admit_v1")){admissions++;out=mode==="admission-unavailable"?{outcome:"BLOCKED",code:"NORMATIVE_PIN_REFERENCE_SNAPSHOT_UNRESOLVED"}:{outcome:"ADMITTED"};}
     else if(url.endsWith("/lf_execution_step_transition_check_v1")){transitions++;out={execution_id:childId,step_id:"pre_write_execution_binding_gate",decision:"ALLOW",effect_authority:false};}
     else if(url.includes("lf_operation_step_contracts?"))out=contracts;
     else if(/\/lf_creator_record_step_leased_v1$/.test(url)){
       const p=JSON.parse(String(init?.body));eq(p.p_execution_id,childId);eq(p.p_actor_execution_id,childId);eq(p.p_step_id,"operational_evidence_pack_check");
       recorded=true;out=specializedFixtureResult(childId,p.p_step_id);
     }else if(url.includes("lf_operation_execution_steps?"))out=recorded?[url.includes("judge_code:")?specializedFixtureRow(childId,"operational_evidence_pack_check","fixture://only"):{step_id:"operational_evidence_pack_check",status:"STEP_CLEAN_PASS"}]:[];
     else if(url.endsWith("/fn_lf_operation_acquire_lease_v1")){const q=JSON.parse(String(init?.body));leases.push(q);out={result:"LEASE_ACQUIRED",execution_id:q.p_execution_id,lease_owner:q.p_lease_owner,lease_fence:1};}
   else if(url.endsWith("/fn_lf_operation_release_lease_v1")){releases.push(JSON.parse(String(init?.body)));out={result:"LEASE_RELEASED"};}
   else throw Error("UNEXPECTED_URL "+url);
     return new Response(JSON.stringify(out),{status:200});
   };
   const response=await handleProfileContinuation("profile_native_creator_step_batch_v1",{execution_id:childId,steps:[{step_id:["write","admission-unavailable"].includes(mode)?"pre_write_execution_binding_gate":"operational_evidence_pack_check",evidence_ref:"fixture://only",evidence_payload:{required_files:["fixture.md"]}}]},config,fetchFn,sha,identity);
   const out=await response.json();eq(actorRead,true);
   if(mode==="valid"){eq(response.status,200);eq(out.outcome,"CREATOR_STEP_BATCH_RECORDED");eq(recorded,true);eq(admissions,1);eq(out.lifecycle.effect_authority,false);}
   else{eq(response.status,403);eq(recorded,false);eq(out.code,mode==="stale"?"CREATOR_CONTINUITY_QUALIFICATION_STALE":["write","admission-unavailable"].includes(mode)?"CREATOR_CONTINUITY_WRITE_GATE_SEPARATE_AUTHORITY_REQUIRED":"CREATOR_CONTINUITY_SUCCESSOR_RECEIPT_INVALID");}
   if(mode==="write"){eq(admissions,1);eq(transitions,1);eq(out.transition.decision,"ALLOW");eq(out.effect_authority,false);eq(out.authority_granted,false);}
   if(mode==="admission-unavailable"){eq(admissions,1);eq(transitions,0);eq(out.lifecycle.warning,"NORMATIVE_PIN_REFERENCE_SNAPSHOT_UNRESOLVED");eq(out.transition,null);}
   if(["wrong-actor","wrong-business","transfer","stale"].includes(mode)){eq(admissions,0);eq(transitions,0);}
 }
});

// Generic lifecycle route (Macrolote 1): a creation from scratch continues without predecessor, binding or candidate.
Deno.test("creator generic lifecycle: fresh creation is admitted, checked per step and never reads the pilot qualification",async()=>{
 const R="cristhianlujan/claude-persona-lf-patch";
 const identity={method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",repository:R,
  workflow_ref:R+"/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main",run_id:"48000000001",workflow_sha:"a".repeat(40)};
 const child={execution_id:"EXEC-SKILL-0123456789ABCDEF",operation_code:"CREACION_PERFIL_LF",target_type:"PERFIL",status:"IN_PROGRESS",
  target_repo:R,target_code:"PERFIL-NUEVO-LF",target_path:"profiles/nuevo",created_by_execution_id:"EXEC-PROFILE-GATE2-0123456789ABCDEF01234567",
  manifest:{governed_caller_method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1",caller_repository:R,caller_workflow_ref:identity.workflow_ref,
   production_authorized:false,promotion_authorized:false,runtime_enabled:false,github_write_executed:false}};
 const contract=[
  {step_id:"init_execution",step_order:0,execution_order:null,required_evidence_keys:[]},
  {step_id:"operational_evidence_pack_check",step_order:16,execution_order:160,required_evidence_keys:["required_files"]},
  {step_id:"pre_write_execution_binding_gate",step_order:30,execution_order:320,required_evidence_keys:[]},
  {step_id:"github_write",step_order:24,execution_order:330,required_evidence_keys:[]},
  {step_id:"github_readback",step_order:25,execution_order:340,required_evidence_keys:[]},
  {step_id:"close",step_order:28,execution_order:370,required_evidence_keys:[]}];
 for(const mode of ["accepted","already-admitted","guidance-misbound","transition-blocked","cursor-blocked","malformed-transition","successor","opener-mismatch","missing-recovery","wrong-recovery"]){
  const calls:string[]=[];let recorded=false;let decides=0;
  const c=mode==="opener-mismatch"?{...child,manifest:{...child.manifest,governed_caller_method:"OTHER"}}:child;
  const fetchFn=async(input:string|URL|Request,init?:RequestInit)=>{
   const url=String(input);calls.push(url);let out:unknown;
   if(url.includes("lf_operation_execution?"))out=[c];
   else if(url.endsWith("/lf_execution_continuation_decide_v1")){decides++;
    out=mode==="successor"?{decision:"SUCCESSOR_REQUIRED",code:"OPERATION_REVISION_INCOMPATIBLE"}:
     (mode==="already-admitted"||decides>1)?{decision:"SAME_EXECUTION",code:"RESUMABLE"}:{decision:"ADMIT_REQUIRED",code:"EXECUTION_NOT_PINNED"};}
   else if(url.endsWith("/lf_execution_admit_v1"))out={outcome:"ADMITTED",idempotent:false,pins:[]};
   else if(url.endsWith("/lf_execution_step_transition_check_v1")){const q=JSON.parse(String(init?.body));eq(q.p_step_id,"operational_evidence_pack_check");
    out=mode==="malformed-transition"?{stage:"E5",receipt_sha256:"c".repeat(64)}:
     mode==="cursor-blocked"?{decision:"BLOCK",stage:"E5",codes:["HARNESS_REQUIRED_STEP_MISMATCH"],
      receipt_sha256:"c".repeat(64),required_next_step:"canonical_design",required_next_step_contract_sha256:"d".repeat(64),effect_authority:false}:
     {decision:mode==="transition-blocked"?"BLOCK":"ALLOW_NORMATIVE_NODE_UNDECLARED",stage:"E5",codes:mode==="transition-blocked"?["LIFECYCLE_NORMATIVE_VIOLATION"]:[],
      receipt_sha256:"c".repeat(64),normative:{undetermined_count:0},
      authorization_guidance:{schema_version:"LF_HARNESS_PROGRESSIVE_AUTHORITY_GUIDANCE_V1",
       step_id:mode==="guidance-misbound"?"other_step":"operational_evidence_pack_check",
       next_action:"CONTINUE_WITHOUT_FUTURE_EFFECT_AUTHORIZATION",effect_authority:false,authority_granted:false,new_block:false}};}
   else if(url.includes("lf_operation_step_contracts?"))out=contract;
   else if(/\/lf_creator_record_step_leased_v1$/.test(url)){recorded=true;out=specializedFixtureResult(child.execution_id,"operational_evidence_pack_check");}
   else if(url.includes("lf_operation_execution_steps?"))out=recorded?[url.includes("judge_code:")?specializedFixtureRow(child.execution_id,"operational_evidence_pack_check","fixture://only"):{step_id:"operational_evidence_pack_check",status:"STEP_CLEAN_PASS"}]:[];
   else if(url.endsWith("/lf_harness_recovery_plan_v1")){
    out=mode==="missing-recovery"?{status:"BLOCKED"}:{
      schema_version:"LF_HARNESS_RECOVERY_PLAN_V1",execution_id:child.execution_id,status:"PLANNED",
      recovery_action:"CONTINUE_SAME_EXECUTION",revision_state:"CURRENT",
      cursor:mode==="wrong-recovery"?"operational_evidence_pack_check":"pre_write_execution_binding_gate",
      steps:mode==="wrong-recovery"?[{step_id:"operational_evidence_pack_check",decision:"RESUME_PENDING"}]:
        [{step_id:"operational_evidence_pack_check",decision:"DONE"},{step_id:"pre_write_execution_binding_gate",decision:"RESUME_PENDING"}]};}
   else if(url.endsWith("/fn_lf_operation_acquire_lease_v1")){const q=JSON.parse(String(init?.body));out={result:"LEASE_ACQUIRED",execution_id:q.p_execution_id,lease_owner:q.p_lease_owner,lease_fence:1};}
   else if(url.endsWith("/fn_lf_operation_release_lease_v1"))out={result:"LEASE_RELEASED"};
   else throw Error("UNEXPECTED_URL "+url);
   return new Response(JSON.stringify(out),{status:200});
  };
  const response=await handleProfileContinuation("profile_native_creator_step_batch_v1",{execution_id:child.execution_id,
   steps:[{step_id:"operational_evidence_pack_check",evidence_ref:"fixture://only",evidence_payload:{required_files:["fixture.md"]}}]},
   {...config,repository:R},fetchFn,identity.workflow_sha,identity);
  const out=await response.json();
  // The generic route never reads the historical continuity qualification, a binding actor or the live revision.
  eq(calls.some(u=>/continuity_qualification|lf_creator_pinned_revision_read_v1|lf_operation_revision_sha256_v1/.test(u)),false);
  if(mode==="accepted"||mode==="already-admitted"||mode==="guidance-misbound"){
   eq([mode,response.status,out.code??null],[mode,200,null]);eq(out.outcome,"CREATOR_STEP_BATCH_RECORDED");eq(recorded,true);eq(out.lifecycle.route,"GENERIC_LIFECYCLE_V1");
   eq(out.lifecycle.admitted_now,mode!=="already-admitted");eq(out.lifecycle.transitions[0].stage,"E5");eq(out.continuation_disposition,"CONTINUE");
   eq(out.lifecycle.transitions[0].authorization_guidance?.next_action??null,
     mode==="guidance-misbound"?null:"CONTINUE_WITHOUT_FUTURE_EFFECT_AUTHORIZATION");
   eq(out.cursor_source,"HARNESS_RECOVERY_PLAN_AND_LEDGER_READBACK");eq(out.next_step,"pre_write_execution_binding_gate");
   eq(out.recovery_plan.pending_steps[0].execute.request.execution_id,child.execution_id);
   eq(calls.filter(u=>u.endsWith("/lf_harness_recovery_plan_v1")).length,1);
   eq(calls.filter(u=>u.endsWith("/lf_execution_admit_v1")).length,mode==="already-admitted"?0:1);
  }else if(mode==="missing-recovery"||mode==="wrong-recovery"){
   eq(response.status,409);eq(out.code,"CREATOR_HARNESS_NEXT_ACTION_UNVERIFIED");eq(recorded,true);eq(out.steps_recorded,1);eq(out.next_step,null);
  }else if(mode==="cursor-blocked"||mode==="malformed-transition"){
   eq(response.status,409);eq(recorded,false);eq(out.steps_recorded,0);eq(out.write_executed,false);eq(out.effect_authority,false);
   eq(out.code,mode==="cursor-blocked"?"LIFECYCLE_TRANSITION_BLOCKED":"LIFECYCLE_TRANSITION_UNAVAILABLE");
   eq(out.next_step,mode==="cursor-blocked"?"canonical_design":null);
   eq(out.next_step_contract_sha256,mode==="cursor-blocked"?"d".repeat(64):null);
   eq(out.cursor_source,mode==="cursor-blocked"?"HARNESS_TRANSITION_CHECK":null);
   eq(calls.some(u=>u.endsWith("/lf_creator_record_step_leased_v1")),false);
   eq(calls.filter(u=>u.endsWith("/fn_lf_operation_release_lease_v1")).length,1);
  }else if(mode==="transition-blocked"){eq(response.status,409);eq(out.code,"LIFECYCLE_TRANSITION_BLOCKED");eq(recorded,false);}
  else if(mode==="successor"){eq(response.status,409);eq(out.code,"LIFECYCLE_OPERATION_REVISION_INCOMPATIBLE");eq(recorded,false);}
  else{eq(response.status,403);eq(out.code,"CREATOR_CONTINUITY_BINDING_REQUIRED");eq(out.generic_route_code,"LIFECYCLE_GENERIC_OPENER_MISMATCH");eq(recorded,false);}
 }
});


// Exercise the actual generic Creator entry point and the existing fenced checkpoint,
// including a new caller invocation that restores the persisted batch. All RPCs here
// are fixture responses: this is transport regression, not live native qualification.
Deno.test("creator generic phase4 checkpoint: persist, restore, replay and fail closed",async()=>{
 const R="cristhianlujan/claude-persona-lf-patch";
 const identity={method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",repository:R,
  workflow_ref:R+"/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main",run_id:"48000000001",workflow_sha:"a".repeat(40)};
 const eid="EXEC-SKILL-0123456789ABCDEF",tree="b".repeat(40),commit="c".repeat(40),blob="d".repeat(40),plan="e".repeat(64);
 const child={execution_id:eid,operation_code:"CREACION_PERFIL_LF",target_type:"PERFIL",status:"IN_PROGRESS",
  target_repo:R,target_code:"PERFIL-NUEVO-LF",target_path:"profiles/nuevo",
  manifest:{governed_caller_method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1",caller_repository:R,caller_workflow_ref:identity.workflow_ref,
   production_authorized:false,promotion_authorized:false,runtime_enabled:false,github_write_executed:false}};
 const steps=["init_execution","canonical_design","rubric","pre_write_execution_binding_gate","github_write","github_readback","close"];
 const contract=steps.map((step_id,step_order)=>({step_id,step_order,execution_order:step_order*10,required_evidence_keys:[]}));
 const design={candidate_tree:tree,candidate_source_ref:{candidate_tree:tree,commit_sha:commit,repository:R,target_path:child.target_path},
  files:[{path:"SKILL.md",blob_sha:blob}]};
 const rows=[{task_id:"rubric.preservation",observation_sha256:"f".repeat(64),decision:"SUPPORTED",finding:"Observed fixture claim and its exact source anchors."}];
 const tasks=[{task_id:rows[0].task_id,gate:"rubric",criterion:"Preserve the applicable source material.",observation_sha256:rows[0].observation_sha256,
  source_refs:[{path:"SKILL.md",blob_sha:blob,line_start:1,line_end:1},{path:"SKILL.md",blob_sha:blob,line_start:2,line_end:2}]}];
 const read={mode:"READ",plan_sha256:plan,candidate_tree:tree,commit_sha:commit};
 const append={...read,mode:"APPEND",batch_index:1,rows,tasks};
 let seq=0,stored:unknown=null,writes=0,releases=0,leased=false,mode="valid",decides=0;
 const fetchFn=async(input:string|URL|Request,init?:RequestInit)=>{
  const url=String(input),q=typeof init?.body==="string"?JSON.parse(init.body):{};let out:unknown;
  if(url.includes("lf_operation_execution_steps?")){
   out=url.includes("evidence_payload")?[{step_id:"canonical_design",status:"STEP_CLEAN_PASS",evidence_payload:{design_complete:
     mode==="source-drift"&&leased?{...design,candidate_source_ref:{...design.candidate_source_ref,commit_sha:"9".repeat(40)}}:design}}]:
    [{step_id:"canonical_design",status:"STEP_CLEAN_PASS"}];
  }else if(url.includes("lf_operation_step_contracts?"))out=contract;
  else if(url.includes("lf_operation_execution?")){
   out=url.includes("checkpoint_seq")?[{...child,checkpoint_seq:seq,checkpoint_payload:stored}]:
    [mode==="opener-mismatch"?{...child,manifest:{...child.manifest,governed_caller_method:"OTHER"}}:child];
  }else if(url.endsWith("/lf_execution_continuation_decide_v1")){
   decides++;out={execution_id:eid,operation_code:child.operation_code,decision:mode==="continuity-drift"&&leased?"SUCCESSOR_REQUIRED":"SAME_EXECUTION"};
  }else if(url.endsWith("/fn_lf_operation_acquire_lease_v1")){
   leased=true;out={result:"LEASE_ACQUIRED",execution_id:eid,lease_owner:q.p_lease_owner,lease_fence:1};
  }else if(url.endsWith("/fn_lf_operation_checkpoint_v1")){
   eq(leased,true);eq(q.p_checkpoint_seq,seq+1);stored=JSON.parse(JSON.stringify(q.p_checkpoint_payload));seq++;writes++;
   out={result:"CHECKPOINT_PERSISTED",checkpoint_seq:seq};
  }else if(url.endsWith("/fn_lf_operation_release_lease_v1")){leased=false;releases++;out={result:"LEASE_RELEASED"};}
  else throw Error("UNEXPECTED_URL "+url);
  return new Response(JSON.stringify(out),{status:200});
 };
 const request=async(checkpoint:unknown,run="48000000001")=>{
  const response=await handleProfileContinuation("profile_native_creator_step_batch_v1",{execution_id:eid,phase4_checkpoint:checkpoint},
   {...config,repository:R},fetchFn,identity.workflow_sha,{...identity,run_id:run});
  return {status:response.status,body:await response.json()};
 };
 const empty=await request(read);eq(empty.status,200);eq(empty.body.batches,[]);eq(empty.body.semantic_pass,false);eq(writes,0);
 const saved=await request(append);eq(saved.status,200);eq(saved.body.checkpoint_seq,1);eq(saved.body.no_step_recorded,true);eq(writes,1);
 const resumed=await request(read,"48000000002");eq(resumed.status,200);eq(resumed.body.batches,saved.body.batches);
 const replay=await request(append,"48000000002");eq(replay.status,200);eq(writes,1);
 const wrong=await request({...read,commit_sha:"9".repeat(40)});eq(wrong.body.code,"CREATOR_PHASE4_CHECKPOINT_CURSOR_OR_SOURCE_MISMATCH");
 const conflict=await request({...append,rows:[{...rows[0],finding:"A different finding cannot overwrite the prior batch."}]});eq(conflict.body.code,"CREATOR_PHASE4_CHECKPOINT_IMMUTABLE_CONFLICT");
 const gap=await request({...append,batch_index:3});eq(gap.body.code,"CREATOR_PHASE4_CHECKPOINT_GAP");
 mode="continuity-drift";const drift=await request({...append,batch_index:2});eq(drift.body.code,"CREATOR_PHASE4_CHECKPOINT_CONTINUITY_CHANGED");
 mode="source-drift";const sourceDrift=await request({...append,batch_index:2});eq(sourceDrift.body.code,"CREATOR_PHASE4_CHECKPOINT_CURSOR_OR_SOURCE_MISMATCH");
 mode="opener-mismatch";const denied=await request(read);eq(denied.status,403);
 eq(writes,1);eq(seq,1);eq(leased,false);eq(releases,6);eq(decides>6,true);
});

const ciSubject:CiSubject={repository:"test/lf",pr:37,head_sha:"a".repeat(40),workflow_ref:".github/workflows/pase.yml",check_name:"PASE",event:"pull_request",run_id:"9001",run_attempt:1};
const ciNow=()=> "2026-12-17T02:00:01Z";
function ciFixture(status="in_progress",conclusion:any=null,overrides:Record<string,unknown>={}){
  const calls:string[]=[];
  const run={id:9001,repository:{full_name:ciSubject.repository},head_repository:{full_name:ciSubject.repository},
    head_sha:ciSubject.head_sha,path:ciSubject.workflow_ref,event:ciSubject.event,run_attempt:1,
    pull_requests:[{number:ciSubject.pr,head:{sha:ciSubject.head_sha}}],status,conclusion,created_at:"2026-12-17T02:00:00Z",...overrides};
  const jobs=[{id:101,run_id:9001,head_sha:ciSubject.head_sha,run_attempt:1,name:"PASE",status,conclusion,
     steps:conclusion==="failure"?[{number:1,name:"G05",status:"completed",conclusion:"failure"},{number:2,name:"PG17",status:"completed",conclusion:"failure"}]:[]}];
  if(conclusion==="failure")jobs.push({id:102,run_id:9001,head_sha:ciSubject.head_sha,run_attempt:1,name:"Parity",status,conclusion,steps:[{number:1,name:"Compare migration",status:"completed",conclusion:"failure"}]});
  return {calls,gh:async(path:string)=>{calls.push(path);
    if(path==="/actions/runs/9001")return run;
    if(path==="/pulls/37")return {number:37,head:{sha:ciSubject.head_sha,repo:{full_name:ciSubject.repository}},base:{repo:{full_name:ciSubject.repository}}};
    if(path==="/actions/runs/9001/attempts/1/jobs?per_page=100&page=1")return {total_count:jobs.length,jobs};
    throw Error("CI_UNEXPECTED_FIXTURE_PATH");
  }};
}
Deno.test("P3b server CI pending reads exact run, PR and attempt jobs",async()=>{
  const f=ciFixture(),got=await verifyCiRun({subject:ciSubject,gh:f.gh,now:ciNow});
  eq(got.state,"VERIFIED");eq(got.source,"SERVER_GITHUB_PUBLIC");
  eq((got.observation as any).status,"in_progress");
  eq((got.observation as any).validation_report,null);
  eq(f.calls,["/actions/runs/9001","/pulls/37","/actions/runs/9001/attempts/1/jobs?per_page=100&page=1"]);
});
Deno.test("P3b server CI terminal success exact scope",async()=>{
  const f=ciFixture("completed","success"),got=await verifyCiRun({subject:ciSubject,gh:f.gh,now:ciNow});
  eq(got.state,"VERIFIED");eq((got.observation as any).conclusion,"success");
});
Deno.test("P3b server CI preserves every failed job and step, never calls logs",async()=>{
  const f=ciFixture("completed","failure"),got=await verifyCiRun({subject:ciSubject,gh:f.gh,now:ciNow});
  eq(got.state,"VERIFIED");const report=(got.observation as any).validation_report;
  eq(report.source,"GITHUB_ACTIONS_JOBS_AND_STEPS");eq(report.failure_count,5);
  eq(report.failures.map((x:any)=>[x.job_id,x.step_number??null]),[[101,null],[101,1],[101,2],[102,null],[102,1]]);
  eq(f.calls.some(p=>p.includes("logs")),false);
});
Deno.test("P3b server CI rejects distinct HEAD, workflow, event, attempt and PR without backup",async()=>{
  for(const wrong of [{head_sha:"f".repeat(40)},{path:".github/workflows/other.yml"},{event:"push"},{run_attempt:2},{pull_requests:[]}]){
    const f=ciFixture("completed","success",wrong);let fallback=0;
    const got=await verifyCiRun({subject:ciSubject,gh:f.gh,backup:async()=>{fallback++;return null},now:ciNow});
    eq(got.state,"REJECTED");eq(got.verified,false);eq(got.code,"CI_SUBJECT_MISMATCH");eq(fallback,0);
  }
});
Deno.test("P3b public reader rate limit uses existing installation-token reader",async()=>{
  const f=ciFixture();const seen:string[]=[];
  const mock=async(input:string|URL|Request,init?:RequestInit)=>{
    const url=new URL(String(input));const headers=new Headers(init?.headers);
    seen.push(url.pathname);
    if(headers.get("authorization")!=="Bearer fixture-installation")return new Response("{}",{status:429});
    if(url.pathname==="/installation/repositories")return new Response(JSON.stringify({repositories:[{full_name:ciSubject.repository}]}));
    const data=await f.gh(url.pathname.slice(("/repos/"+ciSubject.repository).length)+url.search);
    return new Response(JSON.stringify(data));
  };
  const got=await verifyCiRun({subject:ciSubject,now:ciNow,
    gh:(path)=>githubActionsJson(mock,"https://api.github.com/repos/"+ciSubject.repository+path,undefined,"GITHUB_PUBLIC_READBACK"),
    backup:installationActionsReader(mock,ciSubject.repository,"fixture-installation")});
  eq(got.state,"VERIFIED");eq(got.source,"SERVER_BROKER_V2_INSTALLATION_READER");
  eq((got.read_failures as any[])[0].code,"GITHUB_PUBLIC_READBACK_429");
  eq(seen.filter(p=>p==="/installation/repositories").length,1);
});
Deno.test("P3b server CI both readers down produces explicit failure without fabricated evidence",async()=>{
  const got=await verifyCiRun({subject:ciSubject,gh:async()=>{throw Error("GITHUB_PUBLIC_READBACK_429")},
    backup:async()=>{throw Error("GITHUB_AUTH_READBACK_503")},now:ciNow});
  eq(got.state,"UNAVAILABLE");eq(got.verified,false);eq(got.observation,undefined);
  eq((got.read_failures as any[]).map(x=>x.code),["GITHUB_PUBLIC_READBACK_429","GITHUB_AUTH_READBACK_503"]);
});
Deno.test("P3b lifecycle: caller only names run, real G05 port before transition",async()=>{
  const f=ciFixture(),calls:any[]=[];
  const rpc=async(name:string,args:Record<string,unknown>)=>{
    calls.push({name,args});
    if(name==="lf_d06_ci_context_v1")return {result:{state:"READY",subject:ciSubject,
      g05_verified:args.p_observation!==null,subject_verified:args.p_observation!==null}};
    return {result:{decision:"WAIT",effect_authority:false}};
  };
  const identity={repository:ciSubject.repository,run_id:"77",workflow_sha:ciSubject.head_sha};
  const respond=(b:Record<string,unknown>,status=200)=>new Response(JSON.stringify(b),{status});
  const req={op:"transition_decide",execution_id:"EXEC-P3B",step_id:"intake",event:"ENTER",ci_run_id:"9001"};
  const res=await handleHarnessLifecycle(req,rpc,identity,respond,{gh:f.gh,now:ciNow});
  eq(res.status,200);eq(calls.map(x=>x.name),["lf_d06_ci_context_v1","lf_d06_ci_context_v1","lf_execution_transition_decide_v1"]);
  eq(calls[0].args.p_observation,null);
  eq(calls[1].args.p_observation,calls[2].args.p_facts.d06_ci_server.observation);
  eq(calls[2].args.p_facts.d06_ci_server.source,"SERVER_GITHUB_PUBLIC");
  const bad=await handleHarnessLifecycle({...req,facts:{ci_run_observation:{verified:true}}},rpc,identity,respond,{gh:f.gh,now:ciNow});
  eq(bad.status,400);eq((await bad.json()).code,"CI_CALLER_OBSERVATION_FORBIDDEN");eq(calls.length,3);
});
Deno.test("P3b lifecycle rejects G05 failed evidence before normative transition",async()=>{
  const f=ciFixture(),calls:any[]=[];
  const rpc=async(name:string,args:Record<string,unknown>)=>{
    calls.push({name,args});
    if(name==="lf_d06_ci_context_v1")return {result:{state:"READY",subject:ciSubject,g05_verified:false,subject_verified:false}};
    return {result:{decision:"REPAIR",effect_authority:false}};
  };
  const res=await handleHarnessLifecycle({op:"transition_decide",execution_id:"EXEC-P3B",step_id:"intake",event:"ENTER",ci_run_id:"9001"},
    rpc,{repository:ciSubject.repository,run_id:"77"},(b,s=200)=>new Response(JSON.stringify(b),{status:s}),{gh:f.gh,now:ciNow});
  eq(res.status,200);const server=calls[2].args.p_facts.d06_ci_server;
  eq(server.state,"REJECTED");eq(server.code,"CI_G05_OR_SUBJECT_INVALID");eq(server.observation,undefined);
});

Deno.test("D07 rejects missing server proof before any EKB write",async()=>{
 const {persistD07Learning}=await import("./profile_continuation.ts");
 let calls=0;
 const stopped=await persistD07Learning(config,async()=>{calls++;return new Response();},
   async()=>({executionId:"EXEC-X",receipt:"",pin:{},approved:{}}))
   .then(()=>"unexpected",e=>e.message);
 eq(stopped,"GOVERNANCE_APPROVAL_D07_EKB_PROOF_REQUIRED");
 eq(calls,0);
});

Deno.test("D07 OIDC exact receipt exposes read-only handoff, never fake admission; LEGACY unchanged",async()=>{
 const digest="a".repeat(64), deadline="2026-12-17T18:00:00Z";
 const req={op:"transition_decide",execution_id:"EXEC-D07",step_id:"intake",event:"ENTER",ci_run_id:"9001"};
 const identity={repository:ciSubject.repository,run_id:"77",workflow_sha:ciSubject.head_sha};
 const occurrence={event_id:"lf-harness://transition/d07"};
 const repair={next_action:"D07_CORRECT_SAME_CARRIER",effect_authority:false};
 const result={decision:"REPAIR",execution_id:req.execution_id,step_id:req.step_id,event:req.event,
   occurrence,receipt_sha256:digest,effect_authority:false,d06_ci:{decision:"CORREGIR",
     repair,receipt_sha256:digest,requested_run_id:"9001",deadline,effect_authority:false,
     legacy_gate_preserved:true,legacy_decision:"ALLOW_WITH_UNDETERMINED"}};
 let legacy=false,unavailable=false;
 const calls:string[]=[];
 const rpc=async(name:string,args:Record<string,unknown>)=>{
   calls.push(name);
   if(name==="lf_d06_ci_context_v1")return {result:{state:"NOT_APPLICABLE"}};
   if(name==="lf_harness_recovery_plan_v1"){
     eq(args,{p_execution_id:req.execution_id});
     if(unavailable)throw Error("private data must not escape");
     return {result:{schema_version:"LF_HARNESS_RECOVERY_PLAN_V1",execution_id:req.execution_id,
       cursor:req.step_id,status:"PLANNED",recovery_action:"CONTINUE_SAME_EXECUTION",effect_authority:false,
       failure_guidance:{schema_version:"LF_HARNESS_FAILURE_GUIDANCE_V1",execution_id:req.execution_id,
       step_id:req.step_id,effect_authority:false,repair_authorized:false,raw:"PRIVATE_FIXTURE"}}};
   }
   return {result:legacy?{...result,decision:"ALLOW_WITH_UNDETERMINED",d06_ci:{decision:"LEGACY"}}:result};
 };
 const respond=(b:Record<string,unknown>,s=200)=>new Response(JSON.stringify(b),{status:s});
 const invoke=()=>handleHarnessLifecycle(req,rpc,identity,respond,{gh:async()=>{throw Error("unused")}});
 let response=await (await invoke()).json();
 eq(response.result,result);eq(response.admitted_recovery,undefined);
 eq(response.recovery_handoff,{state:"NOT_ADMITTED",code:"DEPENDENCIES_D07_RECOVERY_PORT_UNAVAILABLE",
   action:"Recover the competent same-carrier port and authoritative accumulated budget; do not transfer admission.",
   execution_id:req.execution_id,step_id:req.step_id,event_id:occurrence.event_id,run_id:"9001",
   transition_receipt_sha256:digest,ci_receipt_sha256:digest,deadline,plan_state:"SAME_CURSOR_READ_ONLY",
   budget:null,ekb_state:"CURRENT_STEP_GUIDANCE_ONLY",effect_authority:false});
 if(JSON.stringify(response).includes("PRIVATE_FIXTURE"))throw Error("raw plan leaked");
 unavailable=true;response=await (await invoke()).json();
 eq(response.recovery_handoff.plan_state,"UNAVAILABLE");eq(response.recovery_handoff.budget,null);
 const count=calls.length;legacy=true;response=await (await invoke()).json();
 eq(response,{outcome:"OK",op:"transition_decide",result:{...result,decision:"ALLOW_WITH_UNDETERMINED",
   d06_ci:{decision:"LEGACY"}},effect_authority:false});
 eq(calls.slice(count),["lf_d06_ci_context_v1","lf_execution_transition_decide_v1"]);
 const forged=await handleHarnessLifecycle({...req,facts:{admitted_recovery:{}}},rpc,identity,respond);
 eq(forged.status,400);
});

Deno.test("D07 canonical owner order and BLOCK remain recorder outputs",async()=>{
 const req={op:"transition_decide",execution_id:"EXEC-D07",step_id:"intake",event:"ENTER",ci_run_id:"9001"};
 const identity={repository:ciSubject.repository,run_id:"77",workflow_sha:ciSubject.head_sha};
 const order={schema_version:"LF_D07_OWNER_REPAIR_ORDER_V1",state:"DISPATCHED",effect_authority:false,carrier:{owner:"fixture-owner",dispatch_id:1},budget:{attempts_used:1,max_attempts:3,remaining:2}};
 let block=false; const rpc=async(name:string,_args:Record<string,unknown>)=>({result:name==="lf_d06_ci_context_v1"?{state:"NOT_APPLICABLE"}:{decision:block?"BLOCK":"REPAIR",effect_authority:false,d06_ci:{decision:block?"BLOQUEAR":"CORREGIR"},d07_recovery:block?{...order,state:"BLOCKED"}:order}});
 const invoke=()=>handleHarnessLifecycle(req,rpc,identity,(b,s=200)=>new Response(JSON.stringify(b),{status:s}),{gh:async()=>{throw Error("unused")}});
 let body=await (await invoke()).json();eq(body.recovery_handoff,order);eq(body.result.d07_recovery,order);
 block=true;body=await (await invoke()).json();eq(body.result.decision,"BLOCK");eq(body.result.d07_recovery.state,"BLOCKED");eq(body.recovery_handoff,undefined);
});

Deno.test("D07 successor requires exact claimed order scope and new PR HEAD",async()=>{
 const {event,...old}=ciSubject,head="b".repeat(40),runId="9002";
 const spec={prior_subject:old,run_id:runId,order_receipt_sha256:"c".repeat(64),allowed_paths:["src/repair.py"]};
 let path="src/repair.py";const gh=async(ref:string)=>{
  if(ref.startsWith("/compare/"))return {status:"ahead",base_commit:{sha:old.head_sha},merge_base_commit:{sha:old.head_sha},total_commits:1,commits:[{sha:head}],files:[{filename:path,status:"modified"}]};
  if(ref==="/actions/runs/9002")return {id:9002,repository:{full_name:old.repository},head_repository:{full_name:old.repository},head_sha:head,path:old.workflow_ref,event,run_attempt:1,pull_requests:[{number:old.pr,head:{sha:head}}],status:"completed",conclusion:"success",created_at:"2026-12-17T02:00:00Z"};
  if(ref==="/pulls/37")return {number:37,head:{sha:head,repo:{full_name:old.repository}},base:{repo:{full_name:old.repository}}};
  if(ref.startsWith("/actions/runs/9002/attempts/1/jobs"))return {total_count:1,jobs:[{id:101,run_id:9002,head_sha:head,run_attempt:1,name:"PASE",status:"completed",conclusion:"success",steps:[]}]};
  throw Error("CI_UNEXPECTED_FIXTURE_PATH");
 };
 const verified=await verifyRepairSuccessor(spec,gh,undefined,ciNow);eq(verified.state,"VERIFIED");eq((verified.successor_proof as any).head_sha,head);
 path="other.py";const denied=await verifyRepairSuccessor(spec,gh,undefined,ciNow);eq(denied.state,"REJECTED");eq(denied.code,"CI_REPAIR_SUCCESSOR_SCOPE_INVALID");
});

Deno.test("D07 exact claim is OIDC-bound; never falls through to general claim",async()=>{
 const respond=(b:Record<string,unknown>,s=200)=>new Response(JSON.stringify(b),{status:s});
 const unauthenticated={repository:"o/r",run_id:"77",workflow_sha:"a"};
 const caller={method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",repository:"o/r",
  workflow_ref:"o/r/.github/workflows/native.yml@refs/heads/main",workflow_sha:"a".repeat(40),run_id:"77"};
 const body={action:"harness_lifecycle_v1",op:"dispatch_claim_exact",execution_id:"EXEC-X",dispatch_id:7,
  lane:"GPT_NATIVE",owner:"gpt:s1",order_receipt_sha256:"b".repeat(64)};
 const x={schema_version:"LF_D07_EXACT_CLAIM_V1",outcome:"CLAIMED",effect_authority:false,execution_id:"EXEC-X",
  dispatch_id:7,lane:"GPT_NATIVE",owner:"gpt:s1",repair_order_receipt_sha256:body.order_receipt_sha256,allowed_paths:["src/fixture.py"],repair_order:{effect_authority:false}};
 const calls:unknown[]=[];
 const rpc=async(name:string,args:Record<string,unknown>)=>{calls.push({name,args});return {result:x};};
 let r=await handleHarnessLifecycle(body,rpc,caller,respond);
 eq(r.status,200);eq(calls,[{name:"lf_harness_dispatch_claim_exact_v1",args:{p_execution_id:"EXEC-X",p_dispatch_id:7,
  p_lane:"GPT_NATIVE",p_owner:"gpt:s1",p_order_receipt_sha256:body.order_receipt_sha256,p_repository:"o/r"}}]);
 r=await handleHarnessLifecycle(body,rpc,unauthenticated,respond);eq(r.status,403);
 r=await handleHarnessLifecycle({...body,dispatch_id:0},rpc,caller,respond);eq(r.status,400);
 r=await handleHarnessLifecycle({...body,admitted_recovery:{}},rpc,caller,respond);eq(r.status,400);
 eq(calls.length,1);
 r=await handleHarnessLifecycle(body,async()=>({result:{...x,dispatch_id:8}}),caller,respond);eq(r.status,409);
 r=await handleHarnessLifecycle(body,async()=>({result:{outcome:"BLOCKED",effect_authority:false,
  code:"IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_LEASE_LIVE",action:"Recover lease"}}),caller,respond);eq(r.status,409);
 eq((await r.json()).code,"IDEMPOTENCY_CONCURRENCY_D07_DISPATCH_EXACT_LEASE_LIVE");
});

Deno.test("recorded evidence order takes the exact OIDC scope without code or effect authority",async()=>{
 const respond=(b:Record<string,unknown>,s=200)=>new Response(JSON.stringify(b),{status:s});
 const id={repository:"fixture/repo",run_id:"77",workflow_sha:"a"};
 const caller={...id,method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",
  workflow_ref:"fixture/repo/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main",workflow_sha:"a".repeat(40)};
 const body={op:"recorded_step_repair_claim",execution_id:"EXEC-A3",step_id:"contract_judge",source_receipt_sha256:"b".repeat(64)};
 const x={outcome:"CLAIMED",execution_id:body.execution_id,cursor_step:body.step_id,effect_authority:false,
   allowed_paths:[],repair_order:{source_d06_receipt_sha256:body.source_receipt_sha256,effect_authority:false,carrier:{scope:"RECORDED_EVIDENCE_ONLY"}}};
 const calls:unknown[]=[];
 const rpc=async(name:string,args:Record<string,unknown>)=>{calls.push({name,args});return {result:x};};
 let r=await handleHarnessLifecycle(body,rpc,caller,respond);eq(r.status,200);
 eq(calls,[{name:"lf_d07_recorded_step_recovery_v1",args:{p_execution_id:body.execution_id,p_step_id:body.step_id,
   p_source_receipt_sha256:body.source_receipt_sha256,p_repository:caller.repository,p_workflow_ref:caller.workflow_ref}}]);
 r=await handleHarnessLifecycle({...body,repository:"foreign/repo"},rpc,caller,respond);eq(r.status,400);
 r=await handleHarnessLifecycle(body,rpc,id,respond);eq(r.status,403);eq(calls.length,1);
 r=await handleHarnessLifecycle(body,async()=>({result:{...x,allowed_paths:["src/other.py"]}}),caller,respond);eq(r.status,409);
 r=await handleHarnessLifecycle(body,async()=>({error:new Response("unavailable",{status:503})}),caller,respond);eq(r.status,409);
 const unavailable=await r.json();eq(unavailable.effect_authority,false);eq(unavailable.code,"DEPENDENCIES_D07_DISPATCH_EXACT_READBACK_UNAVAILABLE");
});

Deno.test("exact successor source authority rejects foreign identity, tree, scope and effect",()=>{
 const child={execution_id:"EXEC-FIXTURE-ALPHA-005",operation_code:"CREACION_PERFIL_LF",target_code:"PERFIL-FIXTURE-ALPHA-LF",target_path:"profiles/alpha",target_repo:repo,manifest:{creator_continuity_binding:{candidate_tree:"a".repeat(40),operation_revision_sha256:"b".repeat(64)},successor_candidate:{tree:"a".repeat(40),branch:"lf/candidate/alpha",commit_sha:"f".repeat(40)}}};
 const plan=[{path:"profiles/alpha/SKILL.md",blob_sha:"c".repeat(40)}];
 const subject={execution_id:child.execution_id,operation_code:child.operation_code,target_code:child.target_code,target_path:child.target_path,repository:repo,
 operation_revision_sha256:"b".repeat(64),candidate:child.manifest.successor_candidate,write_plan_sha256:"d".repeat(64),write_plan:plan,
 scope:"EXACT_PROFILE_SOURCE_ONLY",publication_route:"LF_MIGRATION_MERGE_TRAIN",runtime_authorized:false,production_authorized:false,promotion_authorized:false,business_effect_authorized:false};
 const receipt=(x:unknown)=>({schema_version:"LF_CREATOR_SOURCE_PUBLICATION_AUTHORITY_V1",subject_sha256:"e".repeat(64),subject:x});
 eq(creatorExactSourceSubject(receipt(subject),child),subject);
 for(const x of [{...subject,execution_id:"EXEC-OTHER"},{...subject,scope:"GLOBAL"},{...subject,runtime_authorized:true},{...subject,candidate:{tree:"f".repeat(40)}},{...subject,publication_route:"DIRECT"}])
  eq(creatorExactSourceSubject(receipt(x),child),null);
 eq(creatorExactSourceFiles([{path:plan[0].path,file_sha:plan[0].blob_sha}],plan,"file_sha"),true);
 eq(creatorExactSourceFiles([{path:plan[0].path,file_sha:"f".repeat(40)}],plan,"file_sha"),false);
 eq(creatorExactSourceFiles([{path:"profiles/other/SKILL.md",file_sha:plan[0].blob_sha}],plan,"file_sha"),false);
 eq(creatorExactSourceFiles([],plan,"file_sha"),false);
});

Deno.test("private native source: exact commit, same verified owner, byte digest, no arbitrary path", async()=>{
  const execution="EXEC-PROFILE-GATE2-EXACTREFERENCE";
  const fixture='{"candidate":"synthetic"}';
  const sha256=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(fixture))),b=>b.toString(16).padStart(2,"0")).join("");
  const ref={repository:"test/private",repository_id:77,commit:"a".repeat(40),sha256,kind:"profile_output" as const};
  const path="native-evidence/"+execution+"/profile-native-output.json";
  const calls:string[]=[];
  const fake=(member:Record<string,unknown>, content=fixture)=>async(u:string|URL|Request,init?:RequestInit)=>{
    const url=String(u);calls.push(url);
    const headers=new Headers(init?.headers);
    if(url.includes("/installation/repositories")){
      eq(headers.get("authorization"),"Bearer fixture");
      return Response.json({total_count:1,repositories:[member]});
    }
    if(url==="https://api.github.com/repos/test/lf"){
      eq(headers.has("authorization"),false);
      return Response.json({owner:{id:10}});
    }
    if(url==="https://api.github.com/repos/test/private/contents/"+path+"?ref="+ref.commit){
      eq(headers.get("authorization"),"Bearer fixture");
      return Response.json({type:"file",path,encoding:"base64",size:content.length,content:btoa(content)});
    }
    throw Error("unexpected");
  };
  const member={full_name:ref.repository,id:77,private:true,owner:{id:10},archived:false,fork:false};
  eq(privateNativeRef({...ref,path:"arbitrary"}),null);
  eq(privateNativeRef({...ref,commit:"main"}),null);
  const valid=await readPrivateNativeMaterial(fake(member),"test/lf","fixture",execution,ref);
  eq(valid.material,{candidate:"synthetic"});
  eq(valid.evidence_ref,"github-private://test/private@"+ref.commit+"/"+path+"#sha256="+sha256);
  for(const [bad,raw] of [[{...member,private:false},fixture],[{...member,owner:{id:99}},fixture],
      [{...member,id:78},fixture],[member,'{"candidate":"altered"}']] as const){
    let rejected=false;
    try{await readPrivateNativeMaterial(fake(bad,raw),"test/lf","fixture",execution,ref)}catch{rejected=true}
    eq(rejected,true);
  }
  let denied=false;
  try{await readPrivateNativeMaterial(fake(member),"test/lf","",execution,ref)}catch{denied=true}
  eq(denied,true);
});

Deno.test("temporary private installation token requires exactly one repository",async()=>{
  const material='{"ok":true}';
  const sha256=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(material))),b=>b.toString(16).padStart(2,"0")).join("");
  const ref={repository:"test/private",repository_id:42,commit:"a".repeat(40),sha256,kind:"profile_output" as const};
  const member={full_name:ref.repository,id:42,private:true,owner:{id:23},archived:false,fork:false};
  const id="EXEC-PROFILE-GATE2-EXACT-TEMP";
  const path="native-evidence/"+id+"/profile-native-output.json";
  for(const count of [1,2]){
    const calls:string[]=[];
    const fetcher=async(u:string|URL|Request,init?:RequestInit)=>{
      const url=String(u);calls.push(url);
      eq(init?.redirect,"error");
      if(url.includes("/installation/repositories"))return Response.json({total_count:count,repositories:count===1?[member]:[member,{full_name:"test/other"}]});
      if(url.endsWith("/repos/test/lf"))return Response.json({owner:{id:23}});
      return Response.json({type:"file",path,encoding:"base64",size:material.length,content:btoa(material)});
    };
    if(count===1){eq((await readPrivateNativeMaterial(fetcher,"test/lf","fixture",id,ref,true)).material,{ok:true});eq(calls.length,3);}
    else {let code="";try{await readPrivateNativeMaterial(fetcher,"test/lf","fixture",id,ref,true)}catch(e){code=(e as Error).message;}eq(code,"GITHUB_INSTALLATION_TOKEN_SCOPE_MISMATCH");eq(calls.length,1);}
  }
});

Deno.test("private DOC variant: same scoped provider, exact catalogue and RUN; no arbitrary input paths",async()=>{
  const raw="fixture document only";
  const sha256=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(raw))),b=>b.toString(16).padStart(2,"0")).join("");
  const scope={execution_id:"EXEC-FIXTURE-DOCUMENT-001",resolution_status:"RESOLVED" as const,business:"TEST",module:"MODULE",profile_code:"PROFILE",skill_code:"SKILL"};
  const binding={...scope,repository:"test/private",repository_id:42,commit:"a".repeat(40),path:"docs/index.md",version:"1.2.3",sha256,asset_code:"FIXTURE-DOC"};
  const catalogue={codigo_activo:binding.asset_code,tipo_activo:"DOC",subtipo_activo:"PROGRAMMING_SPEC",estado_documental:"CANDIDATO",
    estado_operativo:"READ_ONLY",runtime_estado:"CANDIDATE_READ_ONLY",version_normalizada:binding.version,
    url:"github://"+binding.repository+"@"+binding.commit+"/"+binding.path,source_binding:{...binding}};
  const member={full_name:binding.repository,id:42,private:true,owner:{id:23},archived:false,fork:false};
  const calls:string[]=[];
  const fake=(row=member,content=raw,count=1)=>async(u:string|URL|Request,init?:RequestInit)=>{
    const url=String(u);calls.push(url);eq(init?.redirect,"error");
    if(url.includes("/installation/repositories"))return Response.json({total_count:count,repositories:[row]});
    if(url.endsWith("/repos/test/lf"))return Response.json({owner:{id:23}});
    eq(url,"https://api.github.com/repos/test/private/contents/docs/index.md?ref="+binding.commit);
    return Response.json({type:"file",path:binding.path,encoding:"base64",size:content.length,content:btoa(content)});
  };
  const result=await readPrivateBoundDocument(fake(),"test/lf","fixture",scope,binding,catalogue);
  eq(new TextDecoder().decode(result.bytes),raw);
  eq(result.receipt,{...binding,resolver_id:"LF_GITHUB_SOURCE_READBACK_V1",source_ref:catalogue.url,effect_authority:false});
  eq(calls.length,3);
  const invalid=[
    {s:{...scope,execution_id:"EXEC-FOREIGN-001"},b:binding,c:catalogue},
    {s:{...scope,resolution_status:"UNRESOLVED" as never},b:binding,c:catalogue},
    {s:scope,b:{...binding,module:"OTHER"},c:catalogue},
    {s:scope,b:{...binding,path:"../index.md"},c:catalogue},
    {s:scope,b:{...binding,version:"9.9"},c:catalogue},
    {s:scope,b:{...binding,sha256:"b".repeat(64)},c:catalogue},
    {s:scope,b:binding,c:{...catalogue,estado_operativo:"APROBADO"}},
    {s:scope,b:binding,c:{...catalogue,source_binding:{...binding,repository_id:99}}},
  ];
  for(const x of invalid){
    calls.length=0;let rejected=false;
    try{await readPrivateBoundDocument(fake(),"test/lf","fixture",x.s,x.b,x.c)}catch{rejected=true}
    eq(rejected,true);eq(calls.length,0);
  }
  for(const [row,content,count,token] of [[{...member,private:false},raw,1,"fixture"],[{...member,owner:{id:99}},raw,1,"fixture"],[member,"altered content",1,"fixture"],[member,raw,2,"fixture"],[member,raw,1,""]] as const){
    let rejected=false;
    try{await readPrivateBoundDocument(fake(row,content,count),"test/lf",token,scope,binding,catalogue)}catch{rejected=true}
    eq(rejected,true);
  }
});

Deno.test("public native JIT EKB uses exact pinned context and requested codes only",async()=>{
  const base=network();
  const prefix="supabase://public.lf_error_knowledge/";
  const event="supabase://public.lf_eventos/123#context_receipt";
  const authority={resolver_id:"LF_SUPABASE_READBACK_V1",detail_mode:"JIT_BY_CODE",max_items:2,full_entries_to_model:false,policy_sha:"a".repeat(64)};
  const context={schema:"LF_ADMITTED_PROFILE_CONTEXT_V1",consumer_execution_id:id,
    context_receipt:{execution_id:id,status:"READY",lazy_refs:{ekb:prefix+"{codigo}"}},jit_ekb:authority};
  const queries:string[]=[];
  let projected:Record<string,unknown>|null=context;
  let ready=true;
  const fetchFn=async(input:string|URL|Request,init?:RequestInit)=>{
    const url=String(input);
    if(url.endsWith("/lf_profile_native_bridge_prepare_v1"))
      return new Response(JSON.stringify({status:ready?"NATIVE_MODEL_INPUT_READY":"RESEARCH_BASELINE_REQUIRED",
        execution_id:id,operation_code:"EJECUCION_PERFIL_LF",execution_write_mode:"READ_ONLY",
        context_receipt_ref:event,reviewed_execution_evidence:{[event]:projected}}),{status:200});
    if(url.includes("/rest/v1/lf_error_knowledge?")){
      const params=new URL(url).searchParams;
      eq(init?.method,"GET");eq(params.get("select"),"codigo,estado,titulo,prevencion,validacion");
      queries.push(params.get("codigo")??"");eq(params.get("limit"),"2");
      return new Response(JSON.stringify([
        {codigo:"EXAMPLE-42",estado:"activo",titulo:"exact title",prevencion:"prevent",validacion:"verify",private:"not projected"},
        {codigo:"EXAMPLE-43",estado:"INACTIVO",titulo:"inactive"},
        {codigo:"EXTRA-99",estado:"ACTIVO",titulo:"unrequested"},
      ]),{status:200});
    }
    return base.fetchFn(input,init);
  };
  const request={execution_id:id,source_revision:sha,source_digest:digest,jit_ekb_refs:[prefix+"EXAMPLE-42",prefix+"EXAMPLE-43"]};
  const call=()=>handleProfileContinuation(PROFILE_CONTINUE_ACTION,request,config,fetchFn,sha);
  const okay=await call();eq(okay.status,200);
  const first=(await okay.json()).result.reviewed_execution_evidence;
  eq(queries,["in.(EXAMPLE-42,EXAMPLE-43)"]);
  eq(first[prefix+"EXAMPLE-42"],{schema:"LF_ADMITTED_PROFILE_EKB_V1",consumer_execution_id:id,
    projection:"RELATED_EKB_REFERENCE",codigo:"EXAMPLE-42",estado:"activo",titulo:"exact title",prevencion:"prevent",
    validacion:"verify",resolver_id:"LF_SUPABASE_READBACK_V1",policy_sha:"a".repeat(64)});
  eq(first[prefix+"EXAMPLE-43"],undefined);eq(first[prefix+"EXTRA-99"],undefined);
  for(const bad of [null,{...context,consumer_execution_id:"OTHER"},
      {...context,context_receipt:{...context.context_receipt,execution_id:"OTHER"}},
      {...context,jit_ekb:{...authority,max_items:1}},
      {...context,jit_ekb:{...authority,resolver_id:"untrusted"}},
      {...context,jit_ekb:{...authority,full_entries_to_model:true}}]){
    projected=bad;
    const reply=await call();eq(reply.status,200);
    eq((await reply.json()).result.reviewed_execution_evidence[prefix+"EXAMPLE-42"],undefined);
  }
  projected=context;ready=false;const notReady=await call();eq(notReady.status,409);
  eq(queries.length,1);
  ready=true;
  for(const bad of [[prefix+"*"],[prefix+"EXAMPLE-42,EXTRA-99"],[prefix+"EXAMPLE-42",prefix+"EXAMPLE-42"],[prefix+"EXAMPLE-42\n"]]){
    const reply=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{...request,jit_ekb_refs:bad},config,fetchFn,sha);
    eq(reply.status,400);
  }
  eq(queries.length,1);
});

Deno.test("rule citations are read by exact name for the same execution",async()=>{
  const base=network();
  const good="supabase://saly.nucleo_regla_versiones/SALY-LOGIN-A13@4";
  const other="supabase://saly.nucleo_regla_versiones/NO-EXISTE@1";
  const row={schema:"LF_RULE_SOURCE_V1",ref:good,consumer_execution_id:id,business:"SALY",state:"PUBLICADA",text:"x"};
  let reply:unknown={[good]:row};let status=200;const asked:unknown[]=[];
  const fetchFn=async(input:string|URL|Request,init?:RequestInit)=>{
    const url=String(input);
    if(url.endsWith("/lf_profile_native_bridge_prepare_v1"))
      return Response.json({status:"NATIVE_MODEL_INPUT_READY",execution_id:id,operation_code:"EJECUCION_PERFIL_LF",
        execution_write_mode:"READ_ONLY",reviewed_execution_evidence:{kept:{a:1}}});
    if(url.endsWith("/lf_profile_rule_sources_read_v1")){asked.push(JSON.parse(String(init?.body)));return Response.json(reply,{status});}
    return base.fetchFn(input,init);
  };
  const call=(rule_refs:unknown)=>handleProfileContinuation(PROFILE_CONTINUE_ACTION,
    {execution_id:id,source_revision:sha,source_digest:digest,rule_refs},config,fetchFn,sha);
  const evidence=async()=>(await (await call([good,other])).json()).result.reviewed_execution_evidence;
  eq(await evidence(),{kept:{a:1},[good]:row});
  eq(asked,[{p_execution_id:id,p_refs:[good,other]}]);
  for(const bad of [{...row,consumer_execution_id:"OTRA"},{...row,ref:other},{...row,schema:"X"}]){
    reply={[good]:bad};eq(await evidence(),{kept:{a:1}});
  }
  status=500;eq(await evidence(),{kept:{a:1}});
  const before=asked.length;
  for(const bad of [[],[good,good],[good+"#x"],["supabase://otro.nucleo_regla_versiones/A@1"],"x"])
    eq((await call(bad)).status,400);
  eq(asked.length,before);
});

Deno.test("private V3 FAIL uses the existing bridge, with only hashes and failed check IDs",async()=>{
  const keys="context_resolution_valid evidence_supported decision_resolves_objective authority_resolution_valid constraints_preserved claims_authorized materiality_handled_correctly tradeoff_defensible acceptance_detects_wrong_implementation handoff_implementation_ready router_direct_consistency counterfactual_trajectory".split(" ");
  const owner={method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",repository:repo,
    workflow_ref:repo+"/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main",
    run_id:"123456",workflow_sha:sha,event_name:"issues"};
  const manifest={executor_mode:"GPT_NATIVE",executor_provider:"OPENAI_CHATGPT_NATIVE",read_only:true,no_write:true,no_promotion:true,governed_repair_write:false,
    caller_repository:repo,caller_workflow_ref:owner.workflow_ref,router_profile_handoff:{profile_code:"PROFILE-A",channel:"PRODUCTO",
      router_authorization_receipt:{profile_code:"PROFILE-A",profile_execution_allowed:true,effect_authority:false}}};
  for(const kind of ["valid","no_failure","drift","wrong_reference","wrong_owner"]){
    const checks=Object.fromEntries(keys.map(key=>[key,{result:key==="evidence_supported"&&kind!=="no_failure"?false:true,
      reason:"PRIVATE_FIXTURE_REASON",source_refs:["private://fixture"]}]));
    const raw={verdict:"FAIL_FIXTURE",review_mode:"CURRENT_CONTEXT_REVIEW",reviewer_is_producer:true,
      producer_independence_proven:false,model_call_count:0,candidate_sha256:"a".repeat(64),
      scope_packet_sha256:"b".repeat(64),source_refs:["private://fixture"],
      resolved_context_refs:["private://context"],decision_checks:checks};
    const material=JSON.stringify(raw);
    const hash=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(material))),b=>b.toString(16).padStart(2,"0")).join("");
    const ref={repository:"test/private",repository_id:77,commit:sha,sha256:hash,kind:"semantic_judge_review"};
    const path="native-evidence/"+id+"/profile-semantic-judge.json";
    const evidence="github-private://test/private@"+sha+"/"+path+"#sha256="+hash;
    const base=network({manifest});
    let calls=0;
    const fetcher=async(u:string|URL|Request,init?:RequestInit)=>{
      const url=String(u);
      if(url.includes("/installation/repositories"))return Response.json({total_count:1,repositories:[{full_name:ref.repository,id:77,private:true,owner:{id:10},archived:false,fork:false}]});
      if(url==="https://api.github.com/repos/test/lf")return Response.json({owner:{id:kind==="wrong_owner"?11:10}});
      if(url.includes("/contents/"+path))return Response.json({type:"file",path,encoding:"base64",size:material.length,content:btoa(material)});
      if(url.endsWith("/lf_profile_native_bridge_record_semantic_v1")){
        calls++;const payload=JSON.parse(String(init?.body));eq(payload.p_execution_id,id);
        eq(payload.p_evidence_ref,evidence);eq(payload.p_semantic_judge_result.failed_checks,["evidence_supported"]);
        eq(JSON.stringify(payload).includes("PRIVATE_FIXTURE_REASON"),false);
        eq(payload.p_semantic_judge_result.status,"FAIL");
        return Response.json({status:"BLOCKED",blocking_code:"PROFILE_NATIVE_SEMANTIC_FAILURE_RECORDED",step_recorded:true,
          failed_checks:["evidence_supported","PRIVATE-MARKER",{reason:"PRIVATE-MARKER"}],
          next_step:"execute_profile",next_action:"RESUME_SAME_RUN_VIA_D07",source_refs:["PRIVATE-MARKER"]});
      }
      return base.fetchFn(u,init);
    };
    const response=await handleProfileContinuation(PROFILE_CONTINUE_ACTION,{action:PROFILE_CONTINUE_ACTION,execution_id:id,
      source_revision:sha,source_digest:digest,private_material_ref:ref,
      semantic_evidence_ref:kind==="wrong_reference"?"incorrect":evidence,
      semantic_judge_result:{status:"FAIL",verdict:raw.verdict,candidate_sha256:kind==="drift"?"f".repeat(64):raw.candidate_sha256,
        scope_packet_sha256:raw.scope_packet_sha256}}, {...config,githubInstallationToken:"fixture"},fetcher,sha,owner);
    eq(response.status,409);
    eq(calls,kind==="valid"?1:0);
    const body=await response.json();eq(body.step_recorded===true,kind==="valid");
    if(kind==="valid"){
      eq(body.failed_checks,["evidence_supported"]);
      eq(body.next_step,"execute_profile");
      eq(body.next_action,"RESUME_SAME_RUN_VIA_D07");
      eq(JSON.stringify(body).includes("PRIVATE"),false);
    }
  }
});


Deno.test("DOC input transport resolves the current stage and returns only provider metadata",async()=>{
  const content="SYNTHETIC-DOC-PRIVATE-MARKER";
  const hash=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(content))),b=>b.toString(16).padStart(2,"0")).join("");
  const ref={kind:"document_input",repository:"test/private",repository_id:42,commit:sha,sha256:hash};
  const stageRef="supabase://public.lf_eventos/123#context_receipt";
  const wf=repo+"/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main";
  const handoff={profile_code:"PROFILE-A",business:"TEST",channel:"PROGRAMACION",
    router_authorization_receipt:{profile_code:"PROFILE-A",profile_execution_allowed:true,effect_authority:false}};
  const manifest={executor_mode:"GPT_NATIVE",executor_provider:"OPENAI_CHATGPT_NATIVE",read_only:true,
    no_write:true,governed_repair_write:false,caller_repository:repo,caller_workflow_ref:wf,router_profile_handoff:handoff};
  const identity={method:"GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1",
    event_name:"issues",repository:repo,workflow_ref:wf,run_id:"12345",workflow_sha:sha};
  const asset="DOC-FIXTURE", skill="FIXTURE_SKILL", path="docs/index.json";
  const declared={repository:ref.repository,repository_id:ref.repository_id,commit:sha,sha256:hash,
    path,version:"0.3.1",asset_code:asset,business:"TEST",module:"MODULE",profile_code:"PROFILE-A",skill_code:skill};
  const row={codigo_activo:asset,tipo_activo:"DOC",subtipo_activo:"PROGRAMMING_SPEC",estado_documental:"CANDIDATO",
    estado_operativo:"READ_ONLY",runtime_estado:"CANDIDATE_READ_ONLY",version:"0.3.1",
    url:"github://test/private@"+sha+"/"+path,raw_payload:{source_binding:declared}};
  const scope={schema_version:"LF_PROFILE_CONTEXT_SOURCE_V1",status:"RESOLVED",resolution_method:"PINNED_QUALIFIED_CONTEXT_MATERIAL",
    target_type:"MODULE",subject_ref:"MODULE",business:"TEST",canonical_read_only:true,effect_authority:false,
    downstream_execution_allowed:false,context:{asset_code:asset,skill_code:skill}};
  for(const mode of ["ok","unresolved","other_skill","pin_mismatch","wrong_identity","extra_path"]) {
    let reads=0;
    const fetcher=async(u:string|URL|Request,init?:RequestInit)=>{
      const url=String(u);
      if(url.includes("/rest/v1/lf_operation_execution?"))return Response.json([{
        execution_id:id,status:"IN_PROGRESS",operation_code:"EJECUCION_PERFIL_LF",
        target_type:"PERFIL",target_code:"PROFILE-A",target_repo:repo,target_path:"profiles/profile_a/SKILL.md",manifest}]);
      if(url.endsWith("/rpc/lf_profile_execution_channel_context_v1")){
        const body=JSON.parse(init?.body as string);
        eq(body,{p_execution_id:id,p_base_context:{},p_handoff:handoff,p_step_id:"execute_profile"});
        return Response.json(mode==="unresolved"?{status:"BLOCKED"}:{
          status:"READY",server_validated:true,context_stage_id:"execute_profile",context_receipt_ref:stageRef,
          context_receipt_digest:digest,context_capsule:{stage_context:{step_id:"execute_profile",channel_context:{source_context:scope}}}});
      }
      if(url.includes("/rest/v1/lf_operation_execution_steps?"))return Response.json([{
        status:"STEP_PASS_WITH_EVIDENCE",evidence_payload:{skill_selection_closed:true,skill_execution_receipts:[
          {skill_code:mode==="other_skill"?"OTHER_SKILL":skill,status:"DEFERRED_NATIVE_SPEC_REQUIRED",effect_authorized:false}]}}]);
      if(url.includes("/rest/v1/lf_activos?"))return Response.json([mode==="pin_mismatch"?{...row,raw_payload:{source_binding:{...declared,sha256:"f".repeat(64)}}}:row]);
      reads++;
      if(url.includes("/installation/repositories"))return Response.json({total_count:1,repositories:[
        {full_name:ref.repository,id:42,private:true,owner:{id:23},archived:false,fork:false}]});
      if(url.endsWith("/repos/test/lf"))return Response.json({owner:{id:23}});
      if(url.endsWith("/contents/"+path+"?ref="+sha))return Response.json({type:"file",path,encoding:"base64",size:content.length,content:btoa(content)});
      throw Error("unexpected URL");
    };
    const response=await handleProfileContinuation(PROFILE_SOURCE_BIND_ACTION,
      {action:PROFILE_SOURCE_BIND_ACTION,execution_id:id,private_material_ref:mode==="extra_path"?{...ref,path:"wrong"}:ref},
      config,fetcher,sha,mode==="wrong_identity"?{...identity,event_name:"workflow_dispatch"}:identity,"fixture",true);
    const body=await response.json();
    if(mode==="ok"){
      eq(response.status,200);eq(body.outcome,"PRIVATE_DOCUMENT_READBACK_READY");eq(body.source_sha256,hash);
      eq(body.profile_completed,false);eq(body.context_receipt_ref,stageRef);eq(reads,3);
    }else{eq(body.outcome,"BLOCKED");eq(reads,0);}
    eq(JSON.stringify(body).includes(content),false);
    eq(JSON.stringify(body).includes(path),false);
  }
});
