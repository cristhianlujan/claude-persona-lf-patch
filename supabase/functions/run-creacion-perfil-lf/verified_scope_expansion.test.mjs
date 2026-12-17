import test from 'node:test';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {verifyScopeExpansionDecision, readScopeExpansionSources, verifyScopeExpansionQualification} from './verified_proof_evidence.ts';

const base = 'a'.repeat(40), main = 'b'.repeat(40), tree = 'c'.repeat(64), req = 'd'.repeat(64), digest = 'e'.repeat(64), proofSha = 'f'.repeat(64);
const target = 'PERFIL-FIXTURE', slug = 'fixture_profile', caseId = 'NEW-001';
const routeId = 'EXEC-PARENT', childId = 'EXEC-CHILD', run = 'RUN-FIXTURE';
const item = {case_id:caseId,case_sha256:digest,target_code:target,parent_execution_id:routeId,request_sha256:req,baseline_tree_sha256:tree};
function fixture() {
  const literal = 'Extend the existing profile in an isolated sandbox.';
  return {
    child:{execution_id:childId,operation_code:'ACTUALIZACION_PERFIL_LF',status:'IN_PROGRESS',target_code:target,target_path:`profiles/${slug}/SKILL.md`,manifest:{production_authorized:false,initial_main_revision:base,profile_handoff:{via:'SKILL_INVOKER',source_execution_id:routeId,skill_run_id:run}}},
    parent:{execution_id:routeId,operation_code:'EJECUCION_PERFIL_LF',status:'IN_PROGRESS',target_code:target,manifest:{read_only:true,no_write:true,promotion_allowed:false,automatic_impact:false,governed_repair_write:false,no_promotion:false,executor_admission_receipt:{admitted:true,profile_code:target},router_profile_handoff:{profile_code:target,request_sha256:req,literal_request:literal,profile_execution_allowed:true,effect_authority:false,semantic_request:{literal_request:literal},semantic_result:{decision:'RESOLVED',request_sha256:req,allowed_scope:[target],excluded_target_refs:[],semantic_receipt_sha256:digest},router_authorization_receipt:{schema_version:'LF_ROUTER_PROFILE_AUTHORIZATION_RECEIPT_V1',profile_code:target,request_sha256:req,profile_execution_allowed:true,effect_authority:false,gate2_semantic_receipt_sha256:digest}}}},
    invocation:{skill_run_id:run,skill_code:'PROFILE_UPDATE_APPLY',status:'COMPLETED',parent_execution_id:routeId,child_execution_id:childId,profile_code:target},
    authority:{profile_code:target,operation_code:'ACTUALIZACION_PERFIL_LF',status:'ACTIVE',self_update_allowed:true},
    selection:{status:'STEP_PASS_WITH_EVIDENCE',evidence_payload:{recorded_by_rpc:'lf_record_profile_operation_step_v1',mini_judge_result:'STEP_PASS_WITH_EVIDENCE',source_head_sha:base,profile_assessment_sha256:digest,profile_assessment_receipt_id:'123',proof:{decision:'NO_UPDATE_REQUIRED',operational:{status:'UNMEASURED',profile_tree_sha256:tree}}}},
    supplement:{server_trust_context_valid:true,server_trust_context_source:'run-creacion-perfil-lf',server_trust_context:{resolver:'GITHUB_ACTIONS_EVOLUTION_PROOF_V1',mode:'measure',base_sha:base,profile_slug:slug,trusted_main_sha:main,proof_sha256:proofSha,run_id:'456'},proof:{proof_sha256:proofSha,decision:'SCOPE_EXPANSION_REVIEW_REQUIRED',operational:{profile_tree_sha256:tree,unmeasured_cases:[caseId],problems:[],scope_expansion_candidates:[{...item}]}}},
    review:{case_id:caseId,case_sha256:digest,request_sha256:req,mode:'GPT_NATIVE_CURRENT_CONTEXT',necessity:'The new requirement is not covered by the existing task.',architecture_fit:'Reuse existing contracts and controls without a parallel executor.',preserved_constraints:['No production or shared writes.'],acceptance_checks:['Actual candidate run and existing regression checks.'],source_refs:[`router:request:${req}`,`git:${base}:profiles/${slug}/SKILL.md`,`git:${main}:skills/profile_creator/operational_cases/${slug}/${caseId}.case.json`]}
  };
}
const reject = (mutate, code) => { const f=fixture(); mutate(f); assert.deepEqual(verifyScopeExpansionDecision(f),{ok:false,code}); };

test('supplement binds same child, preserves receipt 35, grants no write and leaves semantic review pending',()=>{
  const f=fixture(), r=verifyScopeExpansionDecision(f); assert.equal(r.ok,true);
  const c=r.evidence.scope_expansion_context;
  assert.equal(c.baseline_receipt_id,'123');assert.equal(c.baseline_receipt_sha256,digest);assert.equal(c.supplemental_run_id,'456');
  assert.equal(c.write_authorized,false);assert.equal(c.semantic_qualification_pending,true);
  assert.equal(f.selection.evidence_payload.proof.decision,'NO_UPDATE_REQUIRED');
});
for (const [name,change] of [
  ['wrong parent',f=>f.parent.execution_id='EXEC-OTHER'],
  ['closed parent',f=>f.parent.status='COMPLETED'],
  ['production requested',f=>f.child.manifest.production_authorized=true],
  ['Router denies',f=>f.parent.manifest.router_profile_handoff.profile_execution_allowed=false],
  ['parent promotion enabled',f=>f.parent.manifest.promotion_allowed=true],
  ['parent write enabled',f=>f.parent.manifest.no_write=false],
  ['target excluded',f=>f.parent.manifest.router_profile_handoff.semantic_result.excluded_target_refs=[target]],
  ['receipt mismatch',f=>f.parent.manifest.router_profile_handoff.router_authorization_receipt.gate2_semantic_receipt_sha256=proofSha],
  ['admission missing',f=>delete f.parent.manifest.executor_admission_receipt],
]) test(name,()=>reject(change,'SCOPE_EXPANSION_PARENT_AUTHORITY_INVALID'));
for (const [name,change] of [
  ['wrong invocation child',f=>f.invocation.child_execution_id='EXEC-OTHER'],
  ['revoked authority',f=>f.authority.status='INACTIVE'],
  ['wrong skill',f=>f.invocation.skill_code='OTHER'],
]) test(name,()=>reject(change,'SCOPE_EXPANSION_SKILL_AUTHORITY_INVALID'));
test('unclean selection',()=>reject(f=>f.selection.status='BLOCKED','SCOPE_EXPANSION_BASELINE_NOT_BOUND'));
test('missing proof context',()=>reject(f=>delete f.supplement.server_trust_context,'SCOPE_EXPANSION_PROOF_NOT_VERIFIED'));
test('unchanged decision not expansion',()=>reject(f=>f.supplement.proof.decision='NO_UPDATE_REQUIRED','SCOPE_EXPANSION_PROOF_NOT_VERIFIED'));
test('different baseline tree',()=>reject(f=>f.supplement.proof.operational.profile_tree_sha256='0'.repeat(64),'SCOPE_EXPANSION_PROOF_NOT_VERIFIED'));
test('ambiguous new case',()=>reject(f=>f.supplement.proof.operational.scope_expansion_candidates.push({...item}),'SCOPE_EXPANSION_CASE_AMBIGUOUS'));
test('case belongs to another request',()=>reject(f=>f.supplement.proof.operational.scope_expansion_candidates[0].request_sha256='0'.repeat(64),'SCOPE_EXPANSION_CASE_IDENTITY_MISMATCH'));
test('case is not unmeasured',()=>reject(f=>f.supplement.proof.operational.unmeasured_cases=[],'SCOPE_EXPANSION_CASE_IDENTITY_MISMATCH'));
test('empty architecture review',()=>reject(f=>f.review.architecture_fit='','SCOPE_EXPANSION_REVIEW_INCOMPLETE'));
test('invented source reference',()=>reject(f=>f.review.source_refs[2]='git:noncanonical-source','SCOPE_EXPANSION_REVIEW_INCOMPLETE'));

const hash = async value=>createHash('sha256').update(JSON.stringify(value)).digest('hex');
const body = {schema_version:'PROFILE_OPERATIONAL_CASE_V1',profile_slug:slug,case_id:caseId};
async function sources({changedTree=false,changedBody=false,missing=false}={}) {
  const gh=async p=>p.startsWith('/contents/profiles?')?[{name:slug,type:'dir',sha:changedTree&&p.endsWith(main)?'9'.repeat(40):base}]:missing?null:{type:'file',sha:main,encoding:'base64',content:Buffer.from(JSON.stringify(changedBody?{...body,case_id:'OTHER'}:body)).toString('base64')};
  return readScopeExpansionSources({gh,baseSha:base,trustedMainSha:main,profileSlug:slug,caseId,caseSha256:await hash(body),digestCase:hash});
}
test('exact source digest and profile tree',async()=>{const r=await sources();assert.equal(r.ok,true);assert.equal(r.evidence.case_git_blob_sha,main);});
test('profile changed after baseline',async()=>assert.equal((await sources({changedTree:true})).code,'SCOPE_EXPANSION_BASELINE_PROFILE_CHANGED'));
test('case source substituted',async()=>assert.equal((await sources({changedBody:true})).code,'SCOPE_EXPANSION_CASE_DIGEST_MISMATCH'));
test('case source missing',async()=>assert.equal((await sources({missing:true})).code,'SCOPE_EXPANSION_CASE_SOURCE_MISSING'));

function qualification() {const c=verifyScopeExpansionDecision(fixture()).evidence.scope_expansion_context;return {c,p:{operational:{base_tree_sha256:tree,cases_unmeasured:[caseId],scope_expansion:[{...item,status:'STRUCTURAL_CHECKS_MET',checks_total:10,checks_passed:10,admission_required:true}],scope_expansion_unmeasured_existing_cases:[],scope_expansion_historical_unmeasured_cases:[],scope_expansion_regression_evidence_missing:[],scope_expansion_problems:[],problems:[]}}};}
test('candidate-only structural checks qualified without claiming semantic closure',()=>{const {c,p}=qualification();assert.equal(verifyScopeExpansionQualification(p,c),true);assert.equal(c.semantic_qualification_pending,true);});
test('never-measured history remains unknown while new candidate qualifies technically',()=>{const {c,p}=qualification();p.operational.cases_unmeasured.push('OLD');p.operational.scope_expansion_unmeasured_existing_cases.push('OLD');p.operational.scope_expansion_historical_unmeasured_cases.push('OLD');assert.equal(verifyScopeExpansionQualification(p,c),true);assert.equal(c.semantic_qualification_pending,true);});
for(const [name,change] of [
  ['missing regression evidence',p=>p.operational.scope_expansion_regression_evidence_missing.push('OLD')],
  ['history omitted from unmeasured',p=>p.operational.scope_expansion_historical_unmeasured_cases.push('OLD')],
  ['candidate proof omits case',p=>delete p.operational.scope_expansion],
  ['candidate proof replaces case',p=>p.operational.scope_expansion[0].case_sha256='0'.repeat(64)],
  ['candidate checks failed',p=>p.operational.scope_expansion[0].checks_passed=9],
  ['existing regression unmeasured',p=>p.operational.cases_unmeasured.push('OLD')],
  ['invalid evidence',p=>p.operational.problems.push('RUN_REJECTED')],
]) test(name,()=>{const {c,p}=qualification();change(p);assert.equal(verifyScopeExpansionQualification(p,c),false);});
