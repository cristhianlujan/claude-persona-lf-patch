import {test} from 'node:test';
import assert from 'node:assert/strict';
import {attestCreationDestination} from './creation_destination_guard.ts';
const repo='cristhianlujan/claude-persona-lf-patch';
const sha='a'.repeat(40), sha2='b'.repeat(40);
const caller={method:'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1',repository:repo,workflow_ref:repo+'/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main',run_id:'12345',workflow_sha:sha};
const entry=(name,type='dir')=>({name,path:'skills/'+name,sha:sha2,type});
const root='skills/process_designer', code='PROCESS_DESIGNER_LF'; // test identities only; not registered identifiers
function fixture(rows=[entry('skill_creator')],opts={}) {
 const calls=[];let refs=0;
 const get=async path=>{calls.push(path);if(path.endsWith('/git/ref/heads/main')){refs++;return {ok:!(opts.badRef&&refs===1),data:{object:{sha:refs===2&&opts.drift?sha2:sha}}}};if(opts.throwList)throw Error('network');return {ok:!opts.listFail,data:rows}};
 return {calls,get};
}
async function check(rows,opts={},target=code,path=root,c=caller){const f=fixture(rows,opts);return {r:await attestCreationDestination('SKILL_CREATE_APPLY',repo,f.get,target,path,c),calls:f.calls};}
test('positive: exact immutable listing, repeated main, no blob or effect claim',async()=>{const {r,calls}=await check();assert.equal(r.ok,true);assert.equal(r.context.github_destination.absence_verified,true);assert.equal(r.context.main_sha,sha);assert.equal(r.context.target_blob_sha,undefined);assert.equal(r.context.effect_authority,undefined);assert.deepEqual(calls,[`/repos/${repo}/git/ref/heads/main`,`/repos/${repo}/contents/skills?ref=${sha}`,`/repos/${repo}/git/ref/heads/main`]);});
test('existing directory',async()=>assert.equal((await check([entry('process_designer')])).r.code,'CREATION_DESTINATION_EXISTS'));
test('case-insensitive existing file',async()=>assert.equal((await check([entry('PROCESS_DESIGNER','file')])).r.code,'CREATION_DESTINATION_EXISTS'));
test('symlink collision',async()=>assert.equal((await check([entry('process_designer','symlink')])).r.code,'CREATION_DESTINATION_EXISTS'));
test('missing or unauthorized caller before network',async()=>{const {r,calls}=await check(undefined,{},code,root,{...caller,method:'other'});assert.equal(r.code,'CREATION_CALLER_UNBOUND');assert.equal(calls.length,0)});
test('caller repository drift',async()=>assert.equal((await check(undefined,{},code,root,{...caller,repository:'other/repo'})).r.code,'CREATION_CALLER_UNBOUND'));
test('caller workflow drift',async()=>assert.equal((await check(undefined,{},code,root,{...caller,workflow_ref:'other'})).r.code,'CREATION_CALLER_UNBOUND'));
test('invalid caller run',async()=>assert.equal((await check(undefined,{},code,root,{...caller,run_id:'0'})).r.code,'CREATION_CALLER_UNBOUND'));
for(const path of ['skills/../other','skills//process_designer','skills/process_designer/SKILL.md','skills/process_designer/','profiles/process_designer','skills/%2e%2e','skills/Process_Designer'])test('bad path '+path,async()=>{const {r,calls}=await check(undefined,{},code,path);assert.equal(r.code,'CREATION_TARGET_INVALID');assert.equal(calls.length,0)});
test('invalid code before network',async()=>{const {r,calls}=await check(undefined,{},'lowercase');assert.equal(r.code,'CREATION_TARGET_INVALID');assert.equal(calls.length,0)});
test('failed parent listing, including masked 404, never proves absence',async()=>assert.equal((await check([],{listFail:true})).r.code,'CREATION_INVENTORY_INCOMPLETE'));
test('non-array response',async()=>assert.equal((await check({message:'Not Found'})).r.code,'CREATION_INVENTORY_INCOMPLETE'));
test('listing at API cap fails closed',async()=>assert.equal((await check(Array.from({length:1000},(_,i)=>entry('x'+i)))).r.code,'CREATION_INVENTORY_INCOMPLETE'));
test('malformed inventory path',async()=>assert.equal((await check([{...entry('foo'),path:'profiles/foo'}])).r.code,'CREATION_INVENTORY_INVALID'));
test('malformed blob SHA',async()=>assert.equal((await check([{...entry('foo'),sha:'invalid'}])).r.code,'CREATION_INVENTORY_INVALID'));
test('case collision within inventory',async()=>assert.equal((await check([entry('foo'),entry('FOO')])).r.code,'CREATION_INVENTORY_AMBIGUOUS'));
test('main invalid',async()=>assert.equal((await check([],{badRef:true})).r.code,'CREATION_MAIN_UNRESOLVED'));
test('main drift during inventory',async()=>assert.equal((await check([],{drift:true})).r.code,'CREATION_MAIN_DRIFT'));
test('network exception',async()=>assert.equal((await check([],{throwList:true})).r.code,'CREATION_GITHUB_READ_FAILED'));

const profileCode='PERFIL-CANDIDATE-TEST-LF', profileRoot='profiles/candidate_test';
const profileEntry=name=>({...entry(name),path:'profiles/'+name});
async function checkProfile(rows,opts={},target=profileCode,path=profileRoot,c=caller){const f=fixture(rows,opts);return {r:await attestCreationDestination('PROFILE_CREATE_APPLY',repo,f.get,target,path,c),calls:f.calls};}
test('profile: exact new root, no write or route claim',async()=>{const {r,calls}=await checkProfile([profileEntry('existing')]);assert.equal(r.ok,true);assert.equal(r.context.github_destination.parent_path,'profiles');assert.equal(r.context.github_destination.root_path,profileRoot);assert.equal(r.context.target_blob_sha,undefined);assert.equal(r.context.effect_authority,undefined);assert.deepEqual(calls,[`/repos/${repo}/git/ref/heads/main`,`/repos/${repo}/contents/profiles?ref=${sha}`,`/repos/${repo}/git/ref/heads/main`]);});
test('profile: existing candidate root is rejected, not overwritten',async()=>assert.equal((await checkProfile([profileEntry('candidate_test')])).r.code,'CREATION_DESTINATION_EXISTS'));
test('profile: existing root case collision',async()=>assert.equal((await checkProfile([profileEntry('CANDIDATE_TEST')])).r.code,'CREATION_DESTINATION_EXISTS'));
test('profile: wrong asset code',async()=>{const {r,calls}=await checkProfile([],{},code);assert.equal(r.code,'CREATION_TARGET_INVALID');assert.equal(calls.length,0)});
test('profile: wrong root type',async()=>assert.equal((await checkProfile([],{},profileCode,root)).r.code,'CREATION_TARGET_INVALID'));
test('profile: incomplete inventory',async()=>assert.equal((await checkProfile([],{listFail:true})).r.code,'CREATION_INVENTORY_INCOMPLETE'));
test('profile: malformed inventory from skills directory',async()=>assert.equal((await checkProfile([entry('existing')])).r.code,'CREATION_INVENTORY_INVALID'));
test('profile: revision drift',async()=>assert.equal((await checkProfile([],{drift:true})).r.code,'CREATION_MAIN_DRIFT'));
test('profile: invalid caller',async()=>{const {r,calls}=await checkProfile([],{},profileCode,profileRoot,{...caller,method:'other'});assert.equal(r.code,'CREATION_CALLER_UNBOUND');assert.equal(calls.length,0)});
test('update is never routed into creation guard',async()=>{const f=fixture();const r=await attestCreationDestination('SKILL_UPDATE_APPLY',repo,f.get,code,root,caller);assert.equal(r.code,'CREATION_SKILL_UNSUPPORTED');assert.equal(f.calls.length,0)});
