import test from "node:test";
import assert from "node:assert/strict";
import {mode, measuredInputs, evaluateBuild} from "./profile_differential.ts";
const root="profiles/p/", sha="a".repeat(40), digest="e".repeat(64);
const cfg={target:"P",test_only_prefixes:[root+"evals/"],rules:[
 {step:"change_scope",prefixes:[root]},
 {step:"regression_plan",depends:["change_scope"],prefixes:[root+"evals/"]}]};
const contract={contract_sha:digest,allowed:{differential_inputs:cfg}};
const sel={profile_slug:"p",source_head_sha:sha,selected_methods:[],no_additional_method_needed:true,
 server_trust_context_valid:true,server_trust_context:{base_sha:sha,proof_sha256:digest},
 profile_assessment_sha256:digest,measured_patch:{mode,patch_sha256:digest},
 proof:{decision:"UPDATE_REQUIRED",proof_sha256:digest,operational:{unmet_checks:["case1"]}}};
const dec={decision:"UPDATE",evolution_mode:"PATCH",profile_assessment_sha256:digest};
const ex={execution_id:"b",target_code:"P",target_path:root+"SKILL.md",target_repo:"org/test",
 manifest:{initial_main_revision:sha,initial_target_blob_sha:sha,contract_sha:digest,research_baseline_mode:"NOT_REQUIRED"}};
const tree=hash=>async()=>[{path:ex.target_path,name:"SKILL.md",type:"file",sha},
 {path:root+"evals",name:"evals",type:"dir",sha:hash}];
test("test tree only changes the plan",async()=>{
 const a=await measuredInputs(ex,contract,sel,tree(sha)), b=await measuredInputs(ex,contract,sel,tree("b".repeat(40)));
 assert.deepEqual(a.steps.change_scope,b.steps.change_scope);
 assert.notDeepEqual(a.steps.regression_plan,b.steps.regression_plan);
 for(const other of [{target_code:"Q"},{manifest:{}}])assert.equal(await measuredInputs({...ex,...other},contract,sel,tree(sha)),null);
 assert.equal(await measuredInputs(ex,contract,{...sel,server_trust_context_valid:false},tree(sha)),null);
});
test("fresh review on hit and one worker on miss",()=>{
 const claim={source_attempt_id:1,artifact_sha256:digest,build_sha256:digest};
 const {step_result,blocking_codes,assertions_checked,...evidence_payload}=evaluateBuild("change_scope",sel,dec,null);
 const candidate={status:"CANDIDATE",source_execution_id:"a",judge_required:true,claim,evidence_payload};
 const hit=evaluateBuild("change_scope",sel,dec,candidate,()=>assert.fail("reprocessed"));
 assert.ok(hit.harness_reuse);
 assert.throws(()=>evaluateBuild("change_scope",sel,dec,{...candidate,evidence_payload:{}}));
 let calls=0;
 evaluateBuild("regression_plan",sel,dec,null,()=>{calls++;return evaluateBuild("regression_plan",sel,dec,null)});
 assert.equal(calls,1);
});

test("catalog templates bind the exact profile and distinguish missing from unreadable cases",async()=>{
 const prefix="cases/{slug}/";
 const config={...contract,allowed:{differential_inputs:{target_source:"ACTIVE_PROFILE_CATALOG",
  rules:[{step:"change_scope",prefixes:["profiles/{slug}/"]},
   {step:"regression_plan",depends:["change_scope"],prefixes:[prefix]}],
  test_only_prefixes:[],optional_test_prefixes:[prefix]}}};
 const build=(slug,name)=>measuredInputs({...ex,target_code:"PERFIL-"+slug.toUpperCase(),target_path:"profiles/"+slug+"/SKILL.md"},
   config,{...sel,profile_slug:slug},async p=>{
    if(p.startsWith("/contents/cases?") && !name)throw Error("unreadable");
    const [dir,file,type]=p.startsWith("/contents/cases?")?["cases",name,"dir"]:["profiles/"+slug,"SKILL.md","file"];
    return [{path:dir+"/"+file,name:file,type,sha}];
   });
 const a=await build("one","other"), b=await build("one","one"), c=await build("two","other");
 assert.deepEqual(a.steps.change_scope,b.steps.change_scope);
 assert.notDeepEqual(a.steps.regression_plan,b.steps.regression_plan);
 assert.notDeepEqual(a.steps.change_scope,c.steps.change_scope);
 await assert.rejects(build("one",null),/unreadable/);
 assert.equal(await build("../one","other"),null);
});
