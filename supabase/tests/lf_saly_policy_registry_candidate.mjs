import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
const js=JSON.stringify;
const manifest=JSON.parse(readFileSync(new URL('./fixtures/saly_identity_policy_candidate_v1.json',import.meta.url),'utf8'));
const ddlPath='20260827195700_lf_profile_update_policy_inventory_v1.sql';
const code=manifest.policy_code;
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
  // The proposed policy is materialized from the exact two R06 receipts, not from a duplicate catalog.
  // Bind all 57 versions to the decision. New versions remain discoverable and need reconciliation.
  const lanes=policies.map(p=>({lane:p.lane,receipt:results.find(r=>r.lane===p.lane).receipt,
    scope_review:p.scope_review.map(x=>({code:x.code,version_id:x.version_id,role:x.role,decision:x.decision}))}));
  const payload={...manifest.policy_payload,version_bound_scope:lanes};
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
  const scopeProjection=(record,ctx,live,expectedPin)=>{
   if(!record||record.policy_sha!==expectedPin||!match(record,ctx))return {selected:[],blocked:live.length,reason:'POLICY_OR_CONTEXT_MISMATCH'};
   const lane=ctx.medium==='WEB'?'HOME':'P5';
   const declared=record.policy_payload.version_bound_scope.find(x=>x.lane===lane);
   const expectedDecision=lane==='HOME'?'NEW_MEDIUM_RECONCILIATION_AWAIT_OWNER':'PROPOSED_MEDIUM_AWAIT_OWNER';
   const byCode=new Map(declared.scope_review.map(x=>[x.code,x]));
   // Candidate admission only. A changed version, role or disposition cannot inherit selection.
   const selected=live.filter(x=>{
    const pin=byCode.get(x.code);
    return pin&&pin.version_id===x.version_id&&pin.role===x.role&&pin.decision===x.decision
      &&x.decision===expectedDecision&&record.policy_payload.common_role_candidates.includes(x.role);
   }).map(x=>({code:x.code,version_id:x.version_id,scope:'CANDIDATE_ONLY'}));
   return {selected,blocked:live.length-selected.length,reason:'CANDIDATE_NOT_OPERATIONAL',generation_authorized:false};
  };
  let negatives=0, scopeReadback=[];
  for(const c of payload.contexts){
   const r=rows.find(x=>x.operation_code===c.operation_code),ctx={...c,business:'SALY',project:'SALY-001'};
   assert.ok(match(r,ctx));
   const lane=c.medium==='WEB'?'HOME':'P5',live=lanes.find(x=>x.lane===lane).scope_review;
   const selected=scopeProjection(r,ctx,live,sha);assert.equal(selected.selected.length,9);assert.equal(selected.blocked,48);assert.equal(selected.generation_authorized,false);
   for(const bad of [{business:'LF'},{target:'OTHER'},{medium:'PROTOTIPO_APP'},{channel:'APP'},{audience:'ALL'}]){
    assert.ok(!match(r,{...ctx,...bad}));assert.equal(scopeProjection(r,{...ctx,...bad},live,sha).selected.length,0);negatives++;
   }
   assert.equal(scopeProjection(r,ctx,live,'0'.repeat(64)).selected.length,0);negatives++;
   const picked=selected.selected[0],changed=live.map(x=>x.code===picked.code?{...x,version_id:x.version_id+100000}:x);
   assert.equal(scopeProjection(r,ctx,changed,sha).selected.length,8);negatives++;
   const wrongRole=live.map(x=>x.code===picked.code?{...x,role:'CTA'}:x);
   assert.equal(scopeProjection(r,ctx,wrongRole,sha).selected.length,8);negatives++;
   const newRow={...live.find(x=>x.code===picked.code),code:'NEW_UNRECONCILED_ROLE'};
   assert.equal(scopeProjection(r,ctx,[...live,newRow],sha).selected.length,9);negatives++;
   scopeReadback.push({lane,visible:live.length,selected:selected.selected.length,blocked:selected.blocked,generation_authorized:false});
  }
  await q('ROLLBACK TO SAVEPOINT activation_simulation');assert.equal(await count(),0);
  assert.equal(await v('SELECT status value FROM public.lf_policy_versions WHERE policy_code=$1',[code]),'CANDIDATE');
  assert.equal(scopeProjection(null,{...payload.contexts[0]},lanes[0].scope_review,sha).selected.length,0);negatives++;
  console.log('SALY_POLICY_REGISTRY_CANDIDATE_PASS '+js({code,sha,bindings:2,active_bindings:0,synthetic_snapshot:2,negative_cases:negatives+1,identity_receipts:results.map(x=>x.receipt),visible_per_lane:57,scope_projection:scopeReadback,scope_reconciliation:policies.map(p=>({lane:p.lane,counts:p.scope_reconciliation})),effect_authority:false,production_write:false}));
 }finally{await q('ROLLBACK TO SAVEPOINT saly_policy_registry_candidate');}
}
