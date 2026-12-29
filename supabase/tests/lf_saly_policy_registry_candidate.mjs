import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
const js=JSON.stringify;
// PostgreSQL jsonb normalizes object key order. Compare canonical structure,
// retaining array order (including alias path) and every pinned field.
const canonical=x=>Array.isArray(x)?x.map(canonical):x!==null&&typeof x==='object'?Object.fromEntries(Object.keys(x).sort().map(k=>[k,canonical(x[k])])):x;
const equalPin=(a,b)=>js(canonical(a))===js(canonical(b));
const manifest=JSON.parse(readFileSync(new URL('./fixtures/saly_identity_policy_candidate_v1.json',import.meta.url),'utf8'));
const ddlPath='20260827195700_lf_profile_update_policy_inventory_v1.sql';
const code=manifest.policy_code;

// Same policy projection, extended on exact R06 data. It is not a resolver or an
// operational authorization. The former medium authority remains unchanged.
const digest=x=>createHash('sha256').update(js(x)).digest('hex');
export function joinScope(review,matrix){
 const byCode=new Map(matrix.map(x=>[x.code,x]));
 assert.equal(byCode.size,matrix.length);
 assert.equal(review.length,matrix.length);
 assert.equal(new Set(review.map(x=>x.code)).size,review.length);
 return review.map(x=>{
  const m=byCode.get(x.code);
  assert.ok(m&&m.version_id===x.version_id&&m.metadata.token_role===x.role);
  return {code:x.code,version_id:x.version_id,role:x.role,decision:x.decision,
   family:m.family,applies_to:m.metadata.applies_to??[],alias_path:m.alias_path,
   identity_pin:digest(m)};
 });
}
const match=(r,ctx)=>r.policy_payload.business===ctx.business&&r.policy_payload.project===ctx.project&&r.policy_payload.contexts.some(c=>Object.entries(c).every(([k,val])=>ctx[k]===val))&&r.operation_code===ctx.operation_code;
export function scopeProjection(record,ctx,live,expectedPin){
 const denied=reason=>({visible:live.length,selected:[],blocked:live.length,reason,generation_authorized:false});
 if(!record||record.policy_sha!==expectedPin||!match(record,ctx))return denied('POLICY_OR_CONTEXT_MISMATCH');
 const p=record.policy_payload,use=p.contextual_use;
 if(!use.registered_medium_candidates.includes(ctx.medium))return denied('MEDIUM_UNKNOWN');
 const lane=ctx.medium==='WEB'?'HOME':'P5';
 const declared=p.version_bound_scope.find(x=>x.lane===lane);
 if(!declared||Object.entries(declared.request).some(([k,v])=>ctx[k]!==v))return denied('R06_CONTEXT_MISMATCH');
 const byCode=new Map(declared.scope_review.map(x=>[x.code,x]));
 if(new Set(live.map(x=>x.code)).size!==live.length)return denied('AMBIGUOUS_IDENTITY_SET');
 const pair=use.cta_pair,pairCodes=[pair.background_code,pair.text_code];
 const reasons=new Map();
 for(const x of live){
  const pin=byCode.get(x.code);
  if(!pin||!equalPin(pin,x)||x.decision==='PRESERVE_RESTRICTION')continue;
  const app=Array.isArray(x.applies_to)&&x.applies_to.includes(use.source_medium_evidence);
  if(lane==='HOME'&&app&&use.web_ui_roles.includes(x.role)){
   reasons.set(x.code,'WEB_FUNCTIONAL_UI_CANDIDATE');
  }else if(lane==='P5'&&x.decision==='PROPOSED_MEDIUM_AWAIT_OWNER'&&p.common_role_candidates.includes(x.role)){
   reasons.set(x.code,'P5_COMMON_MEDIA_CANDIDATE');
  }else if(lane==='P5'&&app&&x.role===pair.required_role&&x.family===pair.required_family&&pairCodes.includes(x.code)){
   reasons.set(x.code,'P5_VISUAL_CTA_CANDIDATE');
  }
 }
 // Dependencies and the CTA pair are closed together, never substituted by hex.
 // Missing or changed dependencies remove only the affected candidates.
 let changed=true;
 while(changed){
  changed=false;
  if(pairCodes.some(c=>!reasons.has(c))){
   for(const c of pairCodes)if(reasons.delete(c))changed=true;
  }
  for(const x of live)if(reasons.has(x.code)&&(!Array.isArray(x.alias_path)||x.alias_path.some(c=>!reasons.has(c)))){
   reasons.delete(x.code);changed=true;
  }
 }
 const selected=live.filter(x=>reasons.has(x.code)).map(x=>({code:x.code,version_id:x.version_id,scope:'CANDIDATE_ONLY',use:reasons.get(x.code)}));
 return {visible:live.length,selected,blocked:live.length-selected.length,reason:'CANDIDATE_NOT_OPERATIONAL',generation_authorized:false};
}

export async function testPolicyRegistry(db,q,v,results,policies,matrices,requests,readbacks){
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
  const lanes=policies.map((p,i)=>({lane:p.lane,receipt:results.find(r=>r.lane===p.lane).receipt,
    request:requests[i],scope_review:joinScope(p.scope_review,matrices[i].rows)}));
  const sourceContract=readbacks.P5.receipt.output.source_contract;
  assert.ok(equalPin(sourceContract,readbacks.HOME.receipt.output.source_contract));
  const payload={...manifest.policy_payload,source_contract:sourceContract,version_bound_scope:lanes};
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
  let negatives=0, scopeReadback=[];
  for(const c of payload.contexts){
   const r=rows.find(x=>x.operation_code===c.operation_code),ctx={...lanes.find(x=>x.lane===(c.medium==='WEB'?'HOME':'P5')).request,...c,business:'SALY',project:'SALY-001'};
   assert.ok(match(r,ctx));
   const lane=c.medium==='WEB'?'HOME':'P5',live=lanes.find(x=>x.lane===lane).scope_review;
   const selected=scopeProjection(r,ctx,live,sha);
   const expected=lane==='HOME'?52:11;
   assert.equal(selected.selected.length,expected,js({lane,reason:selected.reason}));assert.equal(selected.blocked,57-expected);assert.equal(selected.generation_authorized,false);
   const pair=payload.contextual_use.cta_pair, pairCodes=[pair.background_code,pair.text_code];
   assert.ok(pairCodes.every(code=>selected.selected.some(x=>x.code===code&&x.use===(lane==='HOME'?'WEB_FUNCTIONAL_UI_CANDIDATE':'P5_VISUAL_CTA_CANDIDATE'))));
   assert.ok(!selected.selected.some(x=>live.find(z=>z.code===x.code).decision==='PRESERVE_RESTRICTION'));
   if(lane==='P5')assert.ok(selected.selected.filter(x=>x.use==='P5_VISUAL_CTA_CANDIDATE').length===2);
   if(lane==='P5'){
    // Consume from the actual existing P5 chain entry using the exact R09 row.
    // The policy selector stays here (one implementation); Python only consumes
    // the selected contextual values. Actual generation remains prohibited.
    const policyText=await v("SELECT policy_payload::text value FROM public.lf_policy_versions WHERE policy_code=$1 AND policy_sha=$2",[code,sha]);
    const readback={...readbacks.P5,projection:selected,policy_text:policyText,policy_sha256:sha};
    const script=`
import copy,json,sys
sys.path.insert(0,sys.argv[1])
from saly_p5_chain_v1 import start,replay,chain_packet
r=json.load(sys.stdin)
request="Presenta el adelanto de sueldo"
legacy=start(request,official=True,prior_families=[])
legacy_before=chain_packet(legacy)
state=start(request,official=True,prior_families=[],contextual_readback=r)
result=replay(state,contextual_readback=r)
e=result["result"]["payload"]["evidence"]
assert result["stage"]=="BLOCKED" and result["result"]["payload"]["reason"]=="P5_CONTEXTUAL_GENERATION_NOT_AUTHORIZED"
assert len(e["visible_codes"])==57 and len(e["selected_codes"])==11
assert set(e["colors"])=={"brand","cta","on_cta","ink","secondary","white"}
assert len(e["omitted_roles"])==14 and e["font_family"] and not e["resources_verified"]
assert not e["generation_authorized"] and not e["effect_authority"]
assert e["receipt_ref"]==r["receipt"]["evidence_ref"]
assert e["source_contract"]==r["receipt"]["output"]["source_contract"]
assert replay(state,contextual_readback=r)==result
def rejected(fn):
    try: fn()
    except (ValueError,KeyError,TypeError): return
    raise AssertionError("invalid context accepted")
rejected(lambda: replay(state))
for key in ("parent_execution_id","manifest_sha256","policy_sha256","output_text","input_text"):
    bad=copy.deepcopy(r);bad[key]="0"*64
    rejected(lambda: replay(state,contextual_readback=bad))
bad=copy.deepcopy(r);bad["projection"]["selected"][0]["version_id"]+=1
rejected(lambda: replay(state,contextual_readback=bad))
bad=copy.deepcopy(r);bad["projection"]["selected"]=[x for x in bad["projection"]["selected"] if x["code"]!="color.action.primary.bg"];bad["projection"]["blocked"]+=1
rejected(lambda: replay(state,contextual_readback=bad))
assert chain_packet(legacy)==legacy_before
print(json.dumps({"receipt_ref":e["receipt_ref"],"visible":57,"selected":11,"roles_consumed":6,"roles_omitted":14,"negative_cases":8,"replay_preserved":True,"generation_authorized":False,"effect_authority":False,"consumer":"saly_p5_chain_v1:start/replay/chain_packet -> official_identity","scope":"EXACT_PG17_READBACK_ONLY"}))
`;
    const p=spawnSync('python3',['-c',script,fileURLToPath(new URL('../../scripts',import.meta.url))],{input:js(readback),encoding:'utf8',maxBuffer:2*1024*1024});
    assert.equal(p.status,0,p.stderr);console.log('SALY_P5_CONTEXTUAL_CONSUMER_PASS '+p.stdout.trim());
   }else{
    // Same exact persisted R09 carrier and policy selector. Home's existing
    // candidate adapter delegates projection to the actual UI V6 boundary.
    const policyText=await v("SELECT policy_payload::text value FROM public.lf_policy_versions WHERE policy_code=$1 AND policy_sha=$2",[code,sha]);
    const readback={...readbacks.HOME,projection:selected,policy_text:policyText,policy_sha256:sha};
    const p=spawnSync('python3',[fileURLToPath(new URL('./saly_identity_consumer.py',import.meta.url)),'Home-contextual'],{input:js(readback),encoding:'utf8',maxBuffer:2*1024*1024});
    assert.equal(p.status,0,p.stderr);console.log('SALY_HOME_CONTEXTUAL_DESIGN_CANDIDATE_PASS '+p.stdout.trim());
   }
   const matrix=matrices.find((_,i)=>policies[i].lane===lane);
   const foreground=matrix.rows.find(x=>x.code===pair.text_code).hex,background=matrix.rows.find(x=>x.code===pair.background_code).hex;
   const contrast=matrix.contrast.find(x=>x.fg===foreground&&x.bg===background);
   assert.ok(contrast&&contrast.aa_normal===true,'existing C06 CTA normal-text contrast');
   assert.equal(contrast.permission,false,'contrast cannot grant operational permission');
   // A single changed CTA color pin, missing pair member, or stale resource cannot grant the pair.
   for(const bad of [live.filter(x=>x.code!==pairCodes[0]),live.map(x=>x.code===pairCodes[0]?{...x,identity_pin:'0'.repeat(64)}:x),live.map(x=>x.code===pairCodes[0]?{...x,version_id:x.version_id+1}:x)]){
    const z=scopeProjection(r,ctx,bad,sha);assert.ok(pairCodes.every(code=>!z.selected.some(x=>x.code===code)));negatives++;
   }
   for(const bad of [{business:'LF'},{target:'OTHER'},{medium:'PROTOTIPO_APP'},{channel:'APP'},{audience:'ALL'},{purpose:'OTHER'}]){
    assert.ok(!match(r,{...ctx,...bad}));assert.equal(scopeProjection(r,{...ctx,...bad},live,sha).selected.length,0);negatives++;
   }
   assert.equal(scopeProjection(r,ctx,live,'0'.repeat(64)).selected.length,0);negatives++;
   const picked=selected.selected[0],changed=live.map(x=>x.code===picked.code?{...x,version_id:x.version_id+100000}:x);
   assert.ok(scopeProjection(r,ctx,changed,sha).selected.length<expected);negatives++;
   const wrongRole=live.map(x=>x.code===picked.code?{...x,role:'UNDECLARED_ROLE'}:x);
   assert.ok(scopeProjection(r,ctx,wrongRole,sha).selected.length<expected);negatives++;
   const newRow={...live.find(x=>x.code===picked.code),code:'NEW_UNRECONCILED_ROLE'};
   assert.equal(scopeProjection(r,ctx,[...live,newRow],sha).selected.length,expected);
   assert.equal(scopeProjection(r,{...ctx,as_of:'1900-01-01T00:00:00Z'},live,sha).selected.length,0);negatives++;negatives++;
   scopeReadback.push({lane,visible:live.length,selected:selected.selected.length,blocked:selected.blocked,cta_pair:pairCodes,web_recognized_candidate:lane==='HOME',generation_authorized:false});
  }
  await q('ROLLBACK TO SAVEPOINT activation_simulation');assert.equal(await count(),0);
  assert.equal(await v('SELECT status value FROM public.lf_policy_versions WHERE policy_code=$1',[code]),'CANDIDATE');
  assert.equal(scopeProjection(null,{...payload.contexts[0]},lanes[0].scope_review,sha).selected.length,0);negatives++;
  console.log('SALY_POLICY_REGISTRY_CANDIDATE_PASS '+js({code,sha,bindings:2,active_bindings:0,synthetic_snapshot:2,negative_cases:negatives+1,identity_receipts:results.map(x=>x.receipt),visible_per_lane:57,scope_projection:scopeReadback,scope_reconciliation:policies.map(p=>({lane:p.lane,counts:p.scope_reconciliation})),effect_authority:false,production_write:false}));
 }finally{await q('ROLLBACK TO SAVEPOINT saly_policy_registry_candidate');}
}
