// Sandbox candidate only; reuse R06/R09 C06 fixture scope, selector and invoker.
import assert from 'node:assert/strict';
import {testSalyResolver} from './lf_saly_resolver_candidate.mjs';
import {createHash} from 'node:crypto';
import {spawn,spawnSync} from 'node:child_process';
import {createInterface} from 'node:readline';
import {fileURLToPath} from 'node:url';
const js=JSON.stringify,hash=x=>createHash('sha256').update(x).digest('hex');
export async function testDesignIdentity(db,q,v) {
 await testReference(db,q,v,false);
 await testReference(db,q,v,true);
 await testSalyResolver(db,q,v);
}
async function testReference(db,q,v,typography) {
 const worker=fileURLToPath(new URL(typography?'./saly_typography_consumer.py':'./saly_identity_consumer.py',import.meta.url));
 const code=typography?'SALY_APPROVED_TYPOGRAPHY_REF':'SALY_APPROVED_CORE_TOKENS_REF';
 const handler=typography?'lf_skill_h_typography_candidate':'lf_skill_h_identity_candidate';
 const nativeTable=typography?'saly_typography_native_result':'saly_identity_native_result';
 const profile='PERFIL-UI-ARCHITECT',op='EJECUCION_P5_SALY',profileOp='EJECUCION_PERFIL_LF',channel='PRODUCTO';
 const snapshot='babe4d97daca645f69c928e9972ab15ac7f59f29e287494243f100d707555a31';
 const request=typography?{snapshot_sha256:snapshot,scope:'FONT_FAMILY_AND_WEIGHT_STATUS'}:{snapshot_sha256:snapshot,codes:['color.brand.primary','color.action.primary.bg']};
 const manifest={code,version:'0.1.0',effect:'READ_ONLY',provider:typography?'scripts/saly_p5_official_sources_v1.py#load,typography':'scripts/saly_p5_official_sources_v1.py#load,_resolve',provider_blob:'ea7e0009a45b76a72b7541a2c729f633c1910066',request,consumer_operations:[op,profileOp],scope:typography?'FONT_FAMILY_AND_WEIGHT_STATUS':'TWO_COMMON_APPROVED_TOKENS'};
 const pin=hash(js(manifest)),rev='sha256:'+pin;
 const desc={schema_version:'LF_SKILL_SELECTION_DESCRIPTOR_V1',domain:'CAPABILITY',tags:['UNIVERSAL'],description:typography?'Resolve SALY typography family and weight status by pinned source':'Resolve two approved SALY canonical tokens by pinned source',selection_evidence:[{kind:'PURPOSE',value:typography?'Resolve official typography status':'Resolve approved canonical brand and action token',source_section:'contract'}],capability_reference:code+'@0',capability_manifest_sha256:pin,native_spec_preparation:{next_action:'PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT',request_schema:'LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1',required_input:['execution_id','request'],preparation_owner:'SELECTED_NATIVE_PROFILE',generic_auto_invoke:false}};
 await q('INSERT INTO public.lf_capability_current VALUES($1,$2,$3)',[code,'0.1.0',pin]);
 await q('INSERT INTO public.lf_capability_version_registry VALUES($1,$2,$3,$4::jsonb)',[code,'0.1.0',pin,js(manifest)]);
 await q('INSERT INTO public.lf_skill_catalog_v1(skill_code,description,required_operation,handler_fn,effect,input_required,status) VALUES($1,$2,$3,$4,$5,$6,$7)',[code,desc.description,profileOp,handler,'READ_ONLY',['execution_id','request'],'READY']);
 await q('INSERT INTO public.lf_skill_selection_registry_v1 VALUES($1,$2::jsonb,$3,$4,$5,$6,NULL)',[code,js(desc),'CAPABILITY_REFERENCE','github://public-source/'+manifest.provider,rev,'CURRENT']);
 await db.exec(`
CREATE TEMP TABLE ${nativeTable}(parent_id text,request jsonb,pin text,result jsonb,primary key(parent_id,request,pin));
CREATE FUNCTION public.${handler}(p_input jsonb) RETURNS jsonb
LANGUAGE plpgsql STABLE SET search_path TO pg_catalog,public,private,pg_temp AS $f$
DECLARE p text; expected jsonb; x jsonb; out jsonb;
BEGIN
 SELECT cur.manifest_sha256,r.manifest->'request' INTO p,expected FROM public.lf_capability_current cur JOIN public.lf_skill_selection_registry_v1 d ON d.skill_code=cur.capability_code JOIN public.lf_capability_version_registry r USING(capability_code,version,manifest_sha256) WHERE cur.capability_code='${code}' AND d.descriptor_status='CURRENT' AND d.descriptor->>'capability_manifest_sha256'=cur.manifest_sha256;
 x:=p_input->'request';
 IF p IS NULL OR x IS DISTINCT FROM expected THEN RETURN jsonb_build_object('status','BLOCKED','blocking_code','IDENTITY_SOURCE_OR_SCOPE_MISMATCH'); END IF;
 SELECT result INTO out FROM pg_temp.${nativeTable} WHERE parent_id=p_input->>'execution_id' AND request=x AND pin=p;
 IF out IS NULL THEN RETURN jsonb_build_object('status','RUNTIME_REQUIRED','runtime_request',jsonb_build_object('request',x,'pin',p)); END IF;
 RETURN jsonb_build_object('status','COMPLETED','resolved',out,'manifest_sha256',p,'effect_authority',false,'fixture_native_result',true);
END $f$;
REVOKE ALL ON FUNCTION public.${handler}(jsonb) FROM PUBLIC,anon,authenticated,service_role;
`);
 const decision={selected_skill_codes:[code],reason:typography?'Resolve typography family and weight status':'Resolve two canonical identity roles',evidence_refs:['fixture://identity/need'],review_mode:'CURRENT_CONTEXT_REVIEW',descriptor_revisions:{[code]:rev}};
 const p5=typography?'TYPOGRAPHY-FIXTURE-P5':'IDENTITY-FIXTURE-P5',home=typography?'TYPOGRAPHY-FIXTURE-HOME':'IDENTITY-FIXTURE-HOME',policy={effect:'READ_ONLY',business:'SALY',skills:[code]},policyPin=hash(js(policy));
 await q('DELETE FROM c06_operation_policy_snapshot WHERE operation_code=$1',[op]);
 await q('INSERT INTO c06_operation_policy_snapshot VALUES($1,$2,$3::jsonb)',[op,policyPin,js(policy)]);
 await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,manifest) VALUES($1,$2,'IN_PROGRESS','SALY_P5','CREATIVE_PIECE',$3::jsonb)",[p5,op,js({business:'SALY',channel,operation_policy_snapshots:{capability_policy_sha:policyPin},skill_selection_decision:decision})]);
 await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,manifest) VALUES($1,$2,'IN_PROGRESS',$3,'PERFIL',$4::jsonb)",[home,profileOp,profile,js({router_profile_handoff:{literal_request:typography?'Resolve Home B2B typography status':'Resolve Home B2B canonical brand and action tokens',business:'SALY',channel}})]);
 const plan=await v('SELECT public.lf_profile_execution_plan_for_run_v1($1,$2::jsonb) value',[home,js(decision)]);
 assert.equal(plan.status,'READY',js(plan));
 assert.ok(plan.selection_receipt.subscription_observations.some(x=>x.skill_code===code));
 assert.equal((await v('SELECT public.lf_profile_skill_selection_run_bind_v1($1,$2::jsonb,$1) value',[home,js(decision)])).status,'BOUND');
 const invoke=(id,req)=>v('SELECT public.lf_profile_skill_invoke_selected_v1($1,$2,$3,$4::jsonb,NULL) value',[id,channel,code,js({execution_id:id,request:req})]);
 for(const id of [p5,home]){
  assert.equal((await invoke(id,{...request,snapshot_sha256:'0'.repeat(64)})).status,'BLOCKED');
  assert.equal((await invoke(id,typography?{...request,scope:'APPROVE_PENDING_WEIGHT'}:{...request,codes:[...request.codes,'candidate.saly_p4_v046.color.campaign.coral_humano']})).status,'BLOCKED');
 }
 let tail=Promise.resolve();
 const dispatch=(id,req)=>{
  const task=tail.then(async()=>{
   const first=await invoke(id,req);assert.equal(first.status,'RUNTIME_REQUIRED',js(first));assert.equal(first.runtime_request.pin,pin);
   const run=spawnSync('python3',[worker,'provider'],{input:js(first.runtime_request.request),encoding:'utf8'});
   assert.equal(run.status,0,run.stderr);const out=JSON.parse(run.stdout);assert.equal(out.snapshot_sha256,snapshot);
   if(typography){assert.deepEqual(out.typography.approved_weights,[400,600,700]);assert.deepEqual(out.typography.pending_weights,[500]);}else assert.deepEqual(Object.keys(out.tokens).sort(),[...request.codes].sort());
   await q(`INSERT INTO ${nativeTable} VALUES($1,$2::jsonb,$3,$4::jsonb)`,[id,js(req),pin,js(out)]);
   const done=await invoke(id,req);assert.equal(done.status,'COMPLETED',js(done));assert.deepEqual(done.output.resolved,out);
   const replay=await invoke(id,req);assert.equal(replay.skill_run_id,done.skill_run_id);assert.equal(replay.replay,true);
   return done;
  });tail=task.catch(()=>{});return task;
 };
 async function consume(id,name){
  const child=spawn('python3',[worker,name],{stdio:['pipe','pipe','pipe']});let err='';child.stderr.on('data',b=>err+=b);
  const exit=new Promise(resolve=>child.on('close',resolve));let result,receipt;
  try{
   for await(const line of createInterface({input:child.stdout})){
    const m=JSON.parse(line);if(m.request){assert.equal(receipt,undefined);const done=await dispatch(id,m.request);receipt=done.skill_run_id;child.stdin.write(js(done)+'\n');}
    else{result=m;child.stdin.end();}
   }
   assert.equal(await exit,0,err);assert.ok(receipt&&result.done);return {lane:name,receipt,result};
  }finally{child.kill();}
 }
 const consumed=await Promise.all([consume(p5,'P5'),consume(home,'Home')]);
 assert.equal(new Set(consumed.map(x=>x.receipt)).size,2);
 assert.equal(await v("SELECT count(*)::int value FROM public.lf_skill_invocation_v1 WHERE skill_code=$1 AND status='COMPLETED'",[code]),2);
 assert.equal(await v("SELECT count(*)::int value FROM public.lf_profile_skill_selection_receipt_v1 WHERE skill_code=$1",[code]),2);
 // Same stale pin rule: no replay while current manifest has advanced.
 const next={...manifest,version:'0.2.0'},nextPin=hash(js(next));
 await q('INSERT INTO public.lf_capability_version_registry VALUES($1,$2,$3,$4::jsonb)',[code,'0.2.0',nextPin,js(next)]);
 await q("UPDATE public.lf_capability_current SET version='0.2.0',manifest_sha256=$2 WHERE capability_code=$1",[code,nextPin]);
 for(const id of [p5,home]){const denied=await invoke(id,request);assert.equal(denied.status,'BLOCKED');assert.notEqual(denied.replay,true);}
 if(typography){
  assert.deepEqual(consumed[0].result.renderer_pinned_weights,[400,700]);
  assert.deepEqual(consumed[1].result.pending_weight_components,['solicitud_siguiente','accesos']);
  assert.equal(consumed[1].result.C10,'SIN_MIRADA_EN_FRIO');
  console.log('SALY_TYPOGRAPHY_STATUS_CONSUMPTION_CANDIDATE_PASS '+js({consumed,source_snapshot:snapshot,capability:code,fixture_only:true,production_write:false,families_partial:['C07'],negative_cases:6,qualification:false}));
  return;
 }
 const visual=spawnSync('python3',[worker,'direction-regression'],{encoding:'utf8'});
 assert.equal(visual.status,0,visual.stderr);const direction=JSON.parse(visual.stdout);assert.equal(direction.checks,5);assert.equal(direction.legacy_unselected_preserved,true);
 console.log('SALY_HOME_SELECTED_VISUAL_DIRECTION_REGRESSION_PASS '+js(direction));
 console.log('SALY_IDENTITY_CORE_CONSUMPTION_CANDIDATE_PASS '+js({consumed,source_snapshot:snapshot,capability:code,fixture_only:true,production_write:false,families_partial:['C01','C05'],negative_cases:6}));
}

