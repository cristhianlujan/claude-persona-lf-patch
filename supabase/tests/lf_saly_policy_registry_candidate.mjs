import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
const js=JSON.stringify;
const manifest=JSON.parse(readFileSync(new URL('./fixtures/saly_identity_policy_candidate_v1.json',import.meta.url),'utf8'));
const ddlPath='20260827195700_lf_profile_update_policy_inventory_v1.sql';
const code=manifest.policy_code,payload=manifest.policy_payload;
export async function testPolicyRegistry(db,q,v,results,policies){
 await q('SAVEPOINT saly_policy_registry_candidate');
 try{
  assert.equal(results.length,2);assert.ok(results.every(x=>x.visible===57&&x.generation==='BLOCKED'));
  assert.equal(policies.length,2);
  for(const p of policies){
   assert.equal(p.scope_review.length,57);
   assert.ok(p.scope_review.every(x=>x.generation_authorized===false));
   assert.equal(p.scope_reconciliation[p.lane==='P5'?'PROPOSED_MEDIUM_AWAIT_OWNER':'NEW_MEDIUM_RECONCILIATION_AWAIT_OWNER'],9);
   assert.equal(p.scope_reconciliation.PRESERVE_RESTRICTION,5);
   assert.equal(p.scope_reconciliation.SPECIALIZATION_OR_MEDIUM_RESTRICTION,43);
  }
  const ddl=readFileSync(new URL('../migrations/'+ddlPath,import.meta.url));
  assert.equal(createHash('sha1').update(Buffer.from('blob '+ddl.length+'\0')).update(ddl).digest('hex'),'9001fb9386ab9e173ac7e4dfa95ba049b8cb3397');
  // Existing fixture has projected LF tables. Isolate exact canonical policy DDL from those projections.
  for(const name of ['lf_activos','lf_operation_registry']){
   if(await v("SELECT to_regclass('public."+name+"')::text value")) await db.exec('ALTER TABLE public.'+name+' RENAME TO saly_policy_old_'+name);
  }
  await db.exec(`CREATE TABLE public.lf_activos(codigo_activo text CONSTRAINT saly_policy_asset_pk PRIMARY KEY,nombre_canonico text,tipo_activo text,subtipo_activo text);
CREATE TABLE public.lf_operation_registry(operation_code text CONSTRAINT saly_policy_operation_pk PRIMARY KEY);`);
  await db.exec(ddl.toString('utf8'));
  await q('INSERT INTO public.lf_activos VALUES($1,$2,$3,$4)',[code,'SALY identity applicability','POLICY','IDENTITY']);
  const sha=await v("SELECT encode(extensions.digest(convert_to($1::jsonb::text,'UTF8'),'sha256'),'hex') value",[js(payload)]);
  const insert=(pin)=>q("INSERT INTO public.lf_policy_versions(policy_code,policy_version,policy_payload,policy_sha,status,source_ref,created_by_execution_id) VALUES($1,$2,$3::jsonb,$4,'CANDIDATE',$5,'SANDBOX-FIXTURE-NOT-EXECUTION')",[code,manifest.policy_version,js(payload),pin,manifest.source_ref]);
  await q('SAVEPOINT invalid_policy_sha');let rejected=false;
  try{await insert('0'.repeat(64));}catch(e){assert.match(String(e),/POLICY_SHA_MISMATCH/);rejected=true;}
  await q('ROLLBACK TO SAVEPOINT invalid_policy_sha');assert.ok(rejected);
  await insert(sha);
  for(const c of payload.contexts){
   await q('INSERT INTO public.lf_operation_registry VALUES($1)',[c.operation_code]);
   await q("INSERT INTO public.lf_operation_policy_bindings(operation_code,policy_code,policy_role,required,distribution_modes,binding_status,created_by_execution_id) VALUES($1,$2,$3,false,ARRAY['DIRECT'],'INACTIVE','SANDBOX-FIXTURE-NOT-EXECUTION')",[c.operation_code,code,manifest.policy_role]);
  }
  const count=()=>v('SELECT count(*)::int value FROM public.v_lf_operation_policy_snapshot WHERE policy_code=$1',[code]);
  assert.equal(await count(),0);
  assert.equal(await v("SELECT count(*)::int value FROM public.lf_operation_policy_bindings WHERE policy_code=$1 AND binding_status='INACTIVE'",[code]),2);
  await q('SAVEPOINT activation_simulation');
  await q("UPDATE public.lf_policy_versions SET status='ACTIVE' WHERE policy_code=$1",[code]);
  assert.equal(await count(),0);
  await q("UPDATE public.lf_operation_policy_bindings SET binding_status='ACTIVE' WHERE policy_code=$1",[code]);
  assert.equal(await count(),2);
  const rows=await v('SELECT jsonb_agg(to_jsonb(s) ORDER BY operation_code) value FROM public.v_lf_operation_policy_snapshot s WHERE policy_code=$1',[code]);
  assert.ok(rows.every(r=>r.policy_sha===sha&&r.policy_payload.effect_authority===false));
  const match=(r,ctx)=>r.policy_payload.business===ctx.business&&r.policy_payload.project===ctx.project&&r.policy_payload.contexts.some(c=>Object.entries(c).every(([k,val])=>ctx[k]===val))&&r.operation_code===ctx.operation_code;
  let negatives=0;
  for(const c of payload.contexts){
   const r=rows.find(x=>x.operation_code===c.operation_code),ctx={...c,business:'SALY',project:'SALY-001'};
   assert.ok(match(r,ctx));
   for(const bad of [{business:'LF'},{target:'OTHER'},{medium:'PROTOTIPO_APP'},{channel:'APP'},{audience:'ALL'}]){assert.ok(!match(r,{...ctx,...bad}));negatives++;}
  }
  await q('ROLLBACK TO SAVEPOINT activation_simulation');assert.equal(await count(),0);
  assert.equal(await v('SELECT status value FROM public.lf_policy_versions WHERE policy_code=$1',[code]),'CANDIDATE');
  console.log('SALY_POLICY_REGISTRY_CANDIDATE_PASS '+js({code,sha,bindings:2,active_bindings:0,synthetic_snapshot:2,negative_cases:negatives+1,identity_receipts:results.map(x=>x.receipt),visible_per_lane:57,scope_reconciliation:policies.map(p=>({lane:p.lane,counts:p.scope_reconciliation})),effect_authority:false,production_write:false}));
 }finally{await q('ROLLBACK TO SAVEPOINT saly_policy_registry_candidate');}
}
