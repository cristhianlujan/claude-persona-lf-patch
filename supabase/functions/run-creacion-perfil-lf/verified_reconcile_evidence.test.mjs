import test from 'node:test';
import assert from 'node:assert/strict';
import {verifyPostMergeReconcile} from './verified_reconcile_evidence.ts';

const R = 'cristhianlujan/claude-persona-lf-patch';
const ROOT = 'profiles/demo_profile';
const MERGE = 'a'.repeat(40);
const ENTRY = 'b'.repeat(40);
const MAN = 'c'.repeat(40);
const manifestB64 = (pack = 'PACK_1') => Buffer.from(JSON.stringify({profile_pack_id: pack})).toString('base64');

function reader(over = {}) {
  const s = {
    pr: {merged: true, base: {ref: 'main', repo: {full_name: R}}, merge_commit_sha: MERGE},
    compare: {status: 'ahead'}, entry: {sha: ENTRY},
    manifest: {sha: MAN, encoding: 'base64', content: manifestB64()}, listing: [{name: 'SKILL.md'}, {name: 'manifest.json'}], ...over,
  };
  return async (path) => {
    const pick = (v) => { if (v === null) throw new Error('GITHUB_404'); return v; };
    if (path.startsWith('/pulls/')) return pick(s.pr);
    if (path.startsWith('/compare/')) return pick(s.compare);
    if (path.includes('/SKILL.md?ref=')) return pick(s.entry);
    if (/^\/contents\/[^?]*\?ref=/.test(path) && !path.includes('.')) return pick(s.listing);
    if (path.includes('/manifest.json?ref=')) return pick(s.manifest);
    throw new Error('UNEXPECTED_' + path);
  };
}
const run = (gh, evidence = {merge_sha: MERGE, pr_number: 7}, targetRootPath = ROOT) =>
  verifyPostMergeReconcile({repository: R, targetRootPath, evidence, gh});

test('derives entrypoint, manifest and pack from the merge commit', async () => {
  const r = await run(reader());
  assert.deepEqual(r, {ok: true, args: {merge_sha: MERGE, entrypoint_sha: ENTRY, manifest_sha: MAN, profile_pack_id: 'PACK_1', pr_number: 7}});
});

test('caller-asserted entrypoint/manifest/pack are ignored', async () => {
  const r = await run(reader(), {merge_sha: MERGE, pr_number: 7, entrypoint_sha: 'f'.repeat(40), manifest_sha: 'e'.repeat(40), profile_pack_id: 'FAKE'});
  assert.equal(r.ok, true);
  assert.equal(r.args.entrypoint_sha, ENTRY);
  assert.equal(r.args.profile_pack_id, 'PACK_1');
});

const cases = [
  ['bad merge sha', {merge_sha: 'xyz', pr_number: 7}, {}, 'RECONCILE_MERGE_SHA_INVALID'],
  ['bad pr number', {merge_sha: MERGE, pr_number: 0}, {}, 'RECONCILE_PR_NUMBER_INVALID'],
  ['pr missing', undefined, {pr: null}, 'RECONCILE_PR_NOT_FOUND'],
  ['pr not merged', undefined, {pr: {merged: false, base: {ref: 'main', repo: {full_name: R}}, merge_commit_sha: MERGE}}, 'RECONCILE_PR_NOT_MERGED_INTO_MAIN'],
  ['pr into other branch', undefined, {pr: {merged: true, base: {ref: 'dev', repo: {full_name: R}}, merge_commit_sha: MERGE}}, 'RECONCILE_PR_NOT_MERGED_INTO_MAIN'],
  ['pr other repo', undefined, {pr: {merged: true, base: {ref: 'main', repo: {full_name: 'x/y'}}, merge_commit_sha: MERGE}}, 'RECONCILE_PR_NOT_MERGED_INTO_MAIN'],
  ['merge sha mismatch', undefined, {pr: {merged: true, base: {ref: 'main', repo: {full_name: R}}, merge_commit_sha: 'd'.repeat(40)}}, 'RECONCILE_MERGE_SHA_MISMATCH'],
  ['merge not on main', undefined, {compare: {status: 'diverged'}}, 'RECONCILE_MERGE_NOT_ON_MAIN'],
  ['compare fails', undefined, {compare: null}, 'RECONCILE_MERGE_NOT_ON_MAIN'],
  ['entry missing', undefined, {entry: null}, 'RECONCILE_PROFILE_BLOBS_MISSING'],
  ['manifest missing but listed', undefined, {manifest: null}, 'RECONCILE_PROFILE_BLOBS_MISSING'],
  ['manifest not json', undefined, {manifest: {sha: MAN, encoding: 'base64', content: Buffer.from('nope').toString('base64')}}, 'RECONCILE_MANIFEST_UNPARSEABLE'],
  ['manifest no pack', undefined, {manifest: {sha: MAN, encoding: 'base64', content: Buffer.from('{}').toString('base64')}}, 'RECONCILE_PROFILE_PACK_ID_MISSING'],
];
for (const [name, evidence, over, code] of cases) {
  test(`blocks: ${name}`, async () => {
    const r = await run(reader(over), evidence);
    assert.deepEqual(r, {ok: false, code});
  });
}

const skillB64 = (pack) => Buffer.from(`# X\n\nStatus: CANDIDATE\nProfile Pack ID: ${pack}\n\nMore\n`).toString('base64');
const noManifest = (over = {}) => reader({manifest: null, listing: [{name: 'SKILL.md'}, {name: 'contracts'}], entry: {sha: ENTRY, encoding: 'base64', content: skillB64('PACK_NM')}, ...over});

test('pack without manifest.json: manifest_sha null and pack id from the entrypoint', async () => {
  const r = await run(noManifest());
  assert.deepEqual(r, {ok: true, args: {merge_sha: MERGE, entrypoint_sha: ENTRY, manifest_sha: null, profile_pack_id: 'PACK_NM', pr_number: 7}});
});
test('manifest read failing while the listing still shows manifest.json is blocked (never treated as absent)', async () => {
  const r = await run(noManifest({listing: [{name: 'SKILL.md'}, {name: 'manifest.json'}]}));
  assert.deepEqual(r, {ok: false, code: 'RECONCILE_PROFILE_BLOBS_MISSING'});
});
test('manifest missing and listing unreadable is blocked', async () => {
  assert.deepEqual(await run(noManifest({listing: null})), {ok: false, code: 'RECONCILE_PROFILE_BLOBS_MISSING'});
});
test('no manifest and no Profile Pack ID line in the entrypoint is blocked', async () => {
  const r = await run(noManifest({entry: {sha: ENTRY, encoding: 'base64', content: Buffer.from('# X\nno pack here\n').toString('base64')}}));
  assert.deepEqual(r, {ok: false, code: 'RECONCILE_PROFILE_PACK_ID_MISSING'});
});

test('blocks: invalid target root', async () => {
  assert.deepEqual(await run(reader(), undefined, '../etc'), {ok: false, code: 'RECONCILE_TARGET_ROOT_INVALID'});
});

import {profileContinuity} from './verified_reconcile_evidence.ts';

function observe({reads = [], change = false, moved = false, broken = false, missing = false,
                  admit = true, oldMode = '100644', badBinding = false, same = false} = {}) {
  const qualified = '1'.repeat(40), old = '2'.repeat(40), fresh = '3'.repeat(40);
  const profile = 'PERFIL-DEMO';
  const files = [['SKILL.md',ENTRY],['manifest.json',MAN],['old.py',MAN]];
  const binding = {profile_code: profile, repo: R, repo_path: ROOT, commit_sha: qualified,
    readback_files: files.map(([name, sha]) => ({path: ROOT+'/'+name, commit_sha: qualified, file_sha: sha}))};
  if (badBinding) binding.readback_files.pop();
  return profileContinuity({profile, root:ROOT, repo:R, merged:MERGE, binding,
    rpc: async (name, args) => {
      if (missing) throw Error('offline');
      assert.equal(args.p_profile_code, profile);
      return name.includes('eligibility') ? {eligible:admit,reason:'SOURCE_DENIED'} : {admitted:admit,code:'MODE_DENIED'};
    },
    gh: async url => {
      if (url.startsWith('/contents/')) return [{type:'dir', path:ROOT,
        sha: url.endsWith(qualified) || (moved && url.endsWith('main')) || same ? old : fresh}];
      reads.push(url);
      const first = url.includes(old);
      const list = !first && change ? [['SKILL.md',ENTRY],['manifest.json',ENTRY],['new.py',MAN]] : files;
      return {sha:first?old:fresh, truncated:broken,tree:list.map(([path,sha]) =>
        ({type:'blob',path,mode:first?oldMode:'100644',sha}))};
    }});
}
test('verified unchanged subtree preserves evidence without granting authority',async()=>{
  const v=await observe({same:true});
  assert.equal(v.next_action,'PRESERVE_VERIFIED_BINDING');
  assert.equal(v.qualification_granted,false);
  assert.equal(v.effect_authority,false);
});
test('entry unchanged, addition, deletion and manifest change collected',async()=>{
  const v=await observe({change:true,admit:false});
  assert.equal(v.next_action,'REQUALIFY_CHANGED_SCOPE');
  assert.deepEqual(v.changed_paths,[ROOT+'/manifest.json',ROOT+'/new.py',ROOT+'/old.py']);
  assert.deepEqual(v.failures,['SOURCE_DENIED','GPT_NATIVE:MODE_DENIED','CLAUDE_NATIVE:MODE_DENIED']);
});
test('mode-only drift matters',async()=>{
  assert.equal((await observe({oldMode:'100755'})).next_action,'REQUALIFY_CHANGED_SCOPE');
});
test('concurrent same-profile main drift or incomplete source never authorizes reuse',async()=>{
  for (const opt of [{moved:true},{broken:true},{missing:true},{badBinding:true}])
    assert.equal((await observe(opt)).next_action,'REFRESH_EVIDENCE');
});
test('stale admission with identical files requires reconciliation',async()=>{
  assert.equal((await observe({admit:false,same:true})).next_action,'RECONCILE_ADMISSION');
});

test('missing readback never replaces a verified binding or authorizes activation',async()=>{
  const v=await observe({broken:true, missing:true});
  assert.equal(v.next_action,'REFRESH_EVIDENCE');
  assert.equal(v.effect_authority,false);
  assert.equal(v.qualification_granted,false);
  assert.ok(v.failures.includes('FETCH_COMPLETE_PROFILE_INVENTORIES'));
  assert.ok(v.failures.includes('REREAD_SOURCE_ELIGIBILITY'));
  for (const mode of ['GPT_NATIVE','CLAUDE_NATIVE'])
    assert.ok(v.failures.includes(mode+':REREAD_ADMISSION'));
});

test('same tree fetched once, changed inventory never transfers qualification',async()=>{
  const reads=[];
  const v=await observe({same:true,reads});
  assert.equal(reads.length,1);
  assert.equal(v.unchanged_files.length,3);
  const other=await observe({change:true});
  assert.deepEqual(other.unchanged_files,[ROOT+'/SKILL.md']);
  assert.equal(other.qualification_granted,false);
  assert.deepEqual((await observe({moved:true})).unchanged_files,[]);
});

import {continuityNextGate, RECONCILE_RESOLVER} from './verified_reconcile_evidence.ts';
test('report reuses verified reconciliation instead of suggesting premature activation',async()=>{
  const receipt={catalog_reconciled:true,reconciliation_source:RECONCILE_RESOLVER,
    next_gate:'PROFILE_RUNTIME_ACTIVATION_REQUIRED',profile_continuity:await observe({change:true,admit:false})};
  assert.equal(continuityNextGate(receipt),'REQUALIFY_CHANGED_SCOPE');
  assert.equal(continuityNextGate({...receipt,profile_continuity:await observe({missing:true})}),'REFRESH_EVIDENCE');
  assert.equal(continuityNextGate({...receipt,profile_continuity:await observe({admit:false,same:true})}),'RECONCILE_ADMISSION');
  assert.equal(receipt.next_gate,'PROFILE_RUNTIME_ACTIVATION_REQUIRED');
});
test('legacy and unaffected updates retain their report and need no extra lookup',async()=>{
  const r={catalog_reconciled:true,reconciliation_source:RECONCILE_RESOLVER};
  assert.equal(continuityNextGate(r),undefined);
  assert.equal(continuityNextGate({...r,profile_continuity:await observe({same:true})}),undefined);
  assert.equal(continuityNextGate({profile_continuity:await observe({change:true})}),undefined);
});
