import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {test} from 'node:test';
const root=new URL('../../../../',import.meta.url);
const seed=JSON.parse(readFileSync(new URL('./native_evaluation_seed_v1.json',import.meta.url),'utf8'));
const git=(...args)=>execFileSync('git',args,{cwd:root});
const bytes=git('show',seed.source.commit_sha+':'+seed.source.path);
const source=JSON.parse(bytes.toString('utf8'));
const pointer=(doc,p)=>p.slice(1).split('/').reduce((v,k)=>v[k.replaceAll('~1','/').replaceAll('~0','~')],doc);
test('immutable source and exact nonduplicated knowledge references',()=>{
  const blob=createHash('sha1').update('blob '+bytes.length+'\0').update(bytes).digest('hex');
  assert.equal(blob,seed.source.git_blob_sha);
  const specs=source.procedure.quality_standard.criterion_specs;
  assert.deepEqual(seed.coverage.map(x=>pointer(source,x.source_pointer)),specs);
  assert.equal(new Set(seed.coverage.map(x=>x.dimension)).size,seed.coverage.length);
  for(const item of seed.coverage){
    assert.deepEqual(Object.keys(item).sort(),['dimension','source_pointer']);
    const spec=pointer(source,item.source_pointer);
    assert.equal(spec.dimension,item.dimension);
    assert.ok(spec.applies&&spec.pass_if&&spec.fail_if&&spec.evidence);
  }
  assert.deepEqual(pointer(source,seed.verdict_policy_pointer),source.procedure.quality_standard.verdict_policy);
  assert.deepEqual(pointer(source,seed.method_pointer),source.procedure.native_evaluation_method);
  assert.deepEqual(pointer(source,seed.evolution_pointer),source.procedure.judge_evolution_policy);
  assert.deepEqual(pointer(source,seed.cases_pointer),source.scenarios);
});
test('source fragment is not authority or a closed criteria set',()=>{
  assert.equal(seed.status,'SOURCE_MATERIAL_ONLY_PENDING_GOVERNED_INTERFACE');
  assert.equal(seed.integration.active,false);
  assert.equal(seed.integration.qualification,'NOT_QUALIFIED');
  assert.equal(seed.effect_authority,false);
  assert.equal(seed.composition.quantity,'VARIABLE');
  assert.equal(seed.composition.source_locators_are_not_requirement_bindings,true);
  assert.equal(seed.composition.new_material,'CANDIDATE_UNTIL_GOVERNED_QUALIFICATION_AND_PUBLICATION');
  assert.equal(seed.composition.missing_material_evidence,'BLOCK_AFFECTED_JUDGMENT');
  assert.equal(seed.integration.interface,'PENDING_SHARED_CANONICAL_CONTRACT');
  assert.equal(Object.hasOwn(seed,'provided_interfaces'),false);
  assert.equal(Object.hasOwn(seed,'capability_code'),false);
});
