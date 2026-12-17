import test from 'node:test';
import assert from 'node:assert/strict';
import {verifyEvolutionProofRun, PROOF_WORKFLOW_PATH} from './verified_proof_evidence.ts';

const repo='fixture/repo', slug='fixture_profile', base='a'.repeat(40), main='b'.repeat(40), zero='0'.repeat(40), hash='c'.repeat(64);
const stamp='2026-12-09T07:00:00Z';
function setup(over={}) {
  const run={path:PROOF_WORKFLOW_PATH,event:'workflow_dispatch',head_branch:'main',repository:{full_name:repo},head_repository:{full_name:repo},status:'completed',conclusion:'success',display_title:`profile-evolution-proof measure ${slug} ${base} ${zero}`,created_at:stamp,head_sha:main,...over.run};
  const proof={schema:'S26_PROFILE_MEASUREMENT_V1',profile_slug:slug,score:15,required:15,decision:'SCOPE_EXPANSION_REVIEW_REQUIRED',proof_sha256:hash,blocking_codes:[]};
  const envelope={schema:'LF_PROFILE_EVOLUTION_PROOF_ANNOTATION_V1',mode:'measure',profile_slug:slug,base_sha:base,candidate_sha:zero,proof};
  const paths=[];
  const gh=async p=>{paths.push(p);if(p==='/actions/runs/123')return run;if(p==='/git/ref/heads/main')return {object:{sha:over.current??main}};if(p==='/actions/runs/123/jobs')return {jobs:[{name:'proof',conclusion:'success',id:77}]};if(p==='/check-runs/77/annotations')return [{title:'LF_PROFILE_EVOLUTION_PROOF',message:JSON.stringify(envelope)}];throw Error(p);};
  return {paths,input:{repository:repo,mode:'measure',profileSlug:slug,baseSha:base,runId:'123',notBefore:stamp,gh,requireCurrentMain:true,...over.input}};
}
test('current main bound to supplemental proof',async()=>{const s=setup(),r=await verifyEvolutionProofRun(s.input);assert.equal(r.ok,true);assert.equal(r.evidence.server_trust_context.trusted_main_sha,main);assert.equal(s.paths.length,4);});
test('different main blocks before job read',async()=>{const s=setup({current:'f'.repeat(40)});assert.equal((await verifyEvolutionProofRun(s.input)).code,'PROOF_TRUSTED_SOURCE_STALE');assert.equal(s.paths.length,2);});
test('missing run head blocks',async()=>assert.equal((await verifyEvolutionProofRun(setup({run:{head_sha:undefined}}).input)).code,'PROOF_TRUSTED_SOURCE_STALE'));
test('malformed freshness boundary blocks before main read',async()=>{const s=setup({input:{notBefore:'not-a-date'}});assert.equal((await verifyEvolutionProofRun(s.input)).code,'PROOF_RUN_STALE');assert.equal(s.paths.length,1);});
test('old proof rejected',async()=>assert.equal((await verifyEvolutionProofRun(setup({input:{notBefore:'2026-12-09T07:01:00Z'}}).input)).code,'PROOF_RUN_STALE'));
test('existing route does not add current-main lookup',async()=>{const s=setup({input:{requireCurrentMain:false}}),r=await verifyEvolutionProofRun(s.input);assert.equal(r.ok,true);assert.equal(r.evidence.server_trust_context.trusted_main_sha,undefined);assert.equal(s.paths.length,3);});
