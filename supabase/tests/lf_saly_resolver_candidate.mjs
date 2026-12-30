// Candidate only: same existing SQL resolver for both businesses; scope remains authoritative.
// Uses repository fixtures, not live writes, deployment, new tokens or a second resolver.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {spawnSync} from 'node:child_process';
import {fileURLToPath} from 'node:url';
import {testPolicyRegistry} from './lf_saly_policy_registry_candidate.mjs';
import {testLfScope} from '../../skills/source_resolution_ref/tests/lf_scope.mjs';
const js=JSON.stringify,hash=x=>createHash('sha256').update(x).digest('hex');
const root=new URL('../../',import.meta.url);
const paths={
 birth:['skills/profile_creator/kit/birth/skill.json','90654d83786ed0d9e45810439d3cb5c1c9557638'],
 sourcePolicy:['supabase/migrations/20261003041000_superadmin_source_resolution_capability_projection_v1.sql','ebcbdbeb51cb9174df2811f5b9776ab2d7995879'],
 resolver:['supabase/migrations/20261119012046_lf_saly_creative_identity_v02.sql','13d39720c8c2ff10d51d761fcf36dd3cdbb34ea5'],
 medium:['supabase/migrations/20261124040215_lf_saly_creative_owner_state_and_medium_v1.sql','df293eaef5d80a6b7cfc2ca4ee40e2b7ca4f5e61'],
 seed:['sandbox/creative_factory/f1_pg17/fixtures/saly_real_tokens_55_v1.sql','97bfb8823b7b4503aea9c254707940445c116d12'],
 snapshot:['sandbox_runs/saly_v04_final/saly_p5_official_sources_v1.json','58e5da95691833edd6764c89c9b9474cc6811171'],
 home:['skills/profile_creator/operational_cases/ui_architect/runs/RUN-SALY-HOME-COMPOSITION-INTENT-001-CANDIDATE-20261224.json','8516c2fe5c25f92b18eab965a67d247d06c093d8'],
 p5:['scripts/saly_p5_official_sources_v1.py','d71606775e02047d9c5a9d2bde905b421b668521'],
 renderer:['scripts/saly_p5_chat_delivery_v1.py','ab8ec9d6fcc99d84cb822cbde27edf696705e856']
};
function source(key){
 const [path,blob]=paths[key],b=readFileSync(new URL(path,root));
 assert.equal(createHash('sha1').update(Buffer.from('blob '+b.length+'\0')).update(b).digest('hex'),blob,path);
 return b.toString('utf8');
}
function definition(s,signature,ending){
 const start=s.indexOf(signature);assert.ok(start>=0);const end=s.indexOf(ending,start);assert.ok(end>start);
 return s.slice(start,end+ending.length);
}
const current='2026-12-27T12:00:00Z',future='2026-12-29T12:00:00Z';
const sourceRef='supabase://saly.resolve_identity';
const p5Req={business:'SALY',source_ref:sourceRef,project:'SALY-001',channel:'SOCIAL',audience:'B2C',as_of:current,medium:'REDES_SOCIALES',purpose:'PUBLICIDAD_CTA',target:'SALY_P5',operation_code:'EJECUCION_P5_SALY'};
const homeReq={business:'SALY',source_ref:sourceRef,project:'SALY-001',channel:'WEB',audience:'B2B',as_of:current,medium:'WEB',purpose:'OPERACION_B2B',target:'PERFIL-UI-ARCHITECT',operation_code:'EJECUCION_PERFIL_LF'};
const rowsSql="SELECT coalesce(jsonb_agg(to_jsonb(r)||jsonb_build_object('version_number',iv.version_number,'metadata',jsonb_strip_nulls(jsonb_build_object('applies_to',iv.metadata->'applies_to','applies_to_proposed',iv.metadata->'applies_to_proposed','effective_use_state',iv.metadata->'effective_use_state','retired_from_selection',iv.metadata->'retired_from_selection','replaced_by_code',iv.metadata->'replaced_by_code','usage_rule',iv.metadata->'usage_rule','token_role',iv.metadata->'token_role','kind',iv.metadata->'kind','alias_target_code',iv.metadata->'alias_target_code','duplicate_of_code',iv.metadata->'duplicate_of_code'))) ORDER BY r.element_code),'[]'::jsonb) value FROM saly.resolve_identity($1,$2,$3,$4::timestamptz) r JOIN saly.identity_versions iv ON iv.id=r.version_id";
export async function testSalyResolver(db,q,v){
 await q('SAVEPOINT saly_resolver_candidate');
 try{
  const snapshot=JSON.parse(source('snapshot')),approved=snapshot.sources.identity_approved.value;
  const [elements,versions]=[...source('seed').matchAll(/\$salyreg\$\s*(\[[\s\S]*?\])\s*\$salyreg\$/g)].map(m=>JSON.parse(m[1]));
  assert.equal(elements.length,55);assert.equal(versions.length,55);assert.equal(approved.length,57);
  // Extract exact existing definitions; project only columns read by the two real functions.
  const resolver=definition(source('resolver'),'CREATE FUNCTION saly.resolve_identity(','END\n$fn$;');
  const medium=definition(source('medium'),'CREATE FUNCTION saly.creative_item_context_medium_v3(','END; $f$;');
  assert.equal(await v("SELECT to_regclass('saly.identity_versions')::text value"),null);
  await db.exec(`
CREATE SCHEMA IF NOT EXISTS saly;
CREATE TABLE saly.proyecto(id bigint PRIMARY KEY,codigo text NOT NULL);
CREATE TABLE saly.identity_elements(id bigint PRIMARY KEY,project_id bigint,code text,family text,status text,is_required bool);
CREATE TABLE saly.identity_versions(id bigint PRIMARY KEY,element_id bigint,version_number int,channel_code text,audience_code text,value_json jsonb,approval_status text,valid_from timestamptz,valid_to timestamptz,metadata jsonb);
CREATE TABLE saly.creative_orders(id bigint PRIMARY KEY,scope_json jsonb,context_set_id bigint);
CREATE TABLE saly.creative_order_items(id bigint PRIMARY KEY,order_id bigint,context_json jsonb);
CREATE TABLE saly.creative_context_tokens(context_set_id bigint,identity_version_id bigint,role text);
INSERT INTO saly.proyecto VALUES(2,'SALY-001'),(3,'LF');
`);
  for(const e of elements) await q('INSERT INTO saly.identity_elements VALUES($1,$2,$3,$4,$5,$6)',[e.id,e.project_id,e.code,e.family,e.status,e.is_required]);
  const insertVersion=async x=>q('INSERT INTO saly.identity_versions VALUES($1,$2,$3,$4,$5,$6::jsonb,$7,$8::timestamptz,$9::timestamptz,$10::jsonb)',[x.id,x.element_id,x.version_number,x.channel_code,x.audience_code,js(x.value_json),x.approval_status,x.valid_from,x.valid_to,js(x.metadata)]);
  for(const x of versions) await insertVersion(x);
  // LF shape readback: 109 unique GLOBAL/ALL approved rows, no applies_to; synthetic values (not a live export).
  for(let i=0;i<109;i++){const id=10000+i;await q("INSERT INTO saly.identity_elements VALUES($1,3,$2,'RULE','ACTIVE',false)",[id,'fixture.lf.identity.'+String(i).padStart(3,'0')]);await insertVersion({id:id+10000,element_id:id,version_number:1,channel_code:'GLOBAL',audience_code:'ALL',value_json:{value:'lf-fixture-'+i},approval_status:'APPROVED',valid_from:'2026-12-22T00:00:00Z',valid_to:null,metadata:{}});}
  // Two later approved campaign rows: source values and rules already committed. Fixture IDs/dates only.
  const extra=snapshot.sources.identity_pending.value.filter(x=>x.approval==='APPROVED'&&x.status==='ACTIVE');
  assert.equal(extra.length,2);
  for(const [i,x] of extra.entries()){
   const id=1000+i;await q("INSERT INTO saly.identity_elements VALUES($1,2,$2,'COLOR','ACTIVE',false)",[id,x.code]);
   await insertVersion({id:id+1000,element_id:id,version_number:x.version,channel_code:x.channel,audience_code:'ALL',value_json:{value:x.value},approval_status:x.approval,valid_from:'2026-12-22T00:00:00Z',valid_to:null,metadata:{token_role:'ACENTO_CAMPANA',usage_rule:x.usage_rule}});
  }
  // Non-approved weight 500 is not visible as an approved identity row.
  const pending=snapshot.sources.identity_pending.value.find(x=>x.code.endsWith('.font.weight.500'));
  assert.equal(pending.approval,'CANDIDATE');
  await q("INSERT INTO saly.identity_elements VALUES(1100,2,$1,'TYPOGRAPHY','DRAFT',false)",[pending.code]);
  await insertVersion({id:2100,element_id:1100,version_number:pending.version,channel_code:pending.channel,audience_code:'ALL',value_json:{value:pending.value},approval_status:'CANDIDATE',valid_from:null,valid_to:null,metadata:{}});
  await db.exec(resolver);await db.exec(medium);
  const read=ctx=>v(rowsSql,[ctx.project,ctx.channel,ctx.audience,ctx.as_of]);
  // Historical pre-#8503 fixture; preserve original receipts.
  const baseline=await read(p5Req),homeBaseline=await read(homeReq);
  assert.deepEqual(homeBaseline,baseline,'same GLOBAL/ALL lookup, no consumer allowlist');
  assert.deepEqual(baseline.map(x=>({code:x.element_code,family:x.family,version:x.version_number,channel:x.selected_channel,value:x.value_json.value})),approved);
  assert.equal(await v("SELECT md5(jsonb_agg(jsonb_build_object('code',e.code,'applies_to',iv.metadata->'applies_to','proposed',iv.metadata->'applies_to_proposed','state',iv.metadata->'effective_use_state','retired',iv.metadata->'retired_from_selection','replaced_by',iv.metadata->'replaced_by_code','usage_rule',iv.metadata->'usage_rule') ORDER BY e.code)::text) value FROM saly.resolve_identity('SALY-001','WEB','B2B',$1::timestamptz) r JOIN saly.identity_versions iv ON iv.id=r.version_id JOIN saly.identity_elements e ON e.id=iv.element_id",[current]),'2f44b7daae49b3e4b84c5f235f3bee3e');
  // Synthetic future-only probe, no existing token or version modified. Four precedence ranks,
  // independent global successor, new token discovery, and deterministic as-of replay.
  const addProbe=async(id,code)=>q("INSERT INTO saly.identity_elements VALUES($1,2,$2,'RULE','ACTIVE',false)",[id,code]);
  await addProbe(3000,'fixture.identity.scope');await addProbe(3001,'fixture.identity.successor');
  const probe=(id,e,n,ch,a,value,from,to)=>insertVersion({id,element_id:e,version_number:n,channel_code:ch,audience_code:a,value_json:{value},approval_status:'APPROVED',valid_from:from,valid_to:to,metadata:{applies_to:['PROTOTIPO_APP']}});
  for(const [i,ch,a,value] of [[0,'GLOBAL','ALL','global'],[1,'GLOBAL','B2B','audience'],[2,'WEB','ALL','channel'],[3,'WEB','B2B','exact']])
   await probe(4000+i,3000,1,ch,a,value,'2026-12-28T00:00:00Z',null);
  await probe(4100,3001,1,'GLOBAL','ALL','v1','2026-12-28T00:00:00Z','2026-12-29T00:00:00Z');
  await probe(4101,3001,2,'GLOBAL','ALL','v2','2026-12-29T00:00:00Z',null);
  const check=async(ctx,key,expected)=>{const rows=await read(ctx);assert.equal(rows.find(x=>x.element_code===key)?.value_json.value,expected);};
  for(const [channel,audience,expected] of [['WEB','B2B','exact'],['WEB','B2C','channel'],['SOCIAL','B2B','audience'],['SOCIAL','B2C','global']])
   await check({...homeReq,channel,audience,as_of:future},'fixture.identity.scope',expected);
  await check({...p5Req,as_of:'2026-12-28T12:00:00Z'},'fixture.identity.successor','v1');
  await check({...p5Req,as_of:future},'fixture.identity.successor','v2');
  await check({...homeReq,as_of:future},'fixture.identity.successor','v2');
  assert.equal((await read({...p5Req,as_of:future})).length,59);
  assert.equal((await read({...homeReq,as_of:future})).length,59);
  assert.deepEqual(await read(p5Req),baseline);assert.deepEqual(await read(homeReq),baseline);
  // Bind one selected common capability. Existing medium selector consumes exact resolver version IDs.
  const code='SOURCE_RESOLUTION_REF',profile='PERFIL-UI-ARCHITECT',op='EJECUCION_P5_SALY',profileOp='EJECUCION_PERFIL_LF',channel='PRODUCTO';
  // Load the canonical source policy projection, not a new policy.
  const canonical=source('sourcePolicy').split('v_manifest := ')[1].split(';')[0].trim();
  const sourceManifest=await v('SELECT '+canonical+' value');
  const sourcePin=await v("SELECT encode(extensions.digest(convert_to($1::jsonb::text,'UTF8'),'sha256'),'hex') value",[js(sourceManifest)]);
  assert.equal(sourcePin,'499cb12d3380bd7428efc18503179feaca4cd0a7d4da793757aa6e52eaa92566');
  const sourcePolicy={capability_code:sourceManifest.capability_code,version:sourceManifest.version,manifest_sha256:sourcePin,policy_sha256:sourceManifest.contract.policy_sha256,authority:sourceManifest.contract.authority};
  const pack=JSON.parse(readFileSync(new URL('skills/source_resolution_ref/manifest.json',root),'utf8'));
  assert.equal(pack.source_policy_manifest_sha256,sourcePin);
  const sourceContract={...pack.source_contracts.SALY,source_policy:sourcePolicy},lfContract={...pack.source_contracts.LF,source_policy:sourcePolicy},sourceContracts={SALY:sourceContract,LF:lfContract};
  await q('INSERT INTO public.lf_capability_current VALUES($1,$2,$3) ON CONFLICT DO NOTHING',[sourcePolicy.capability_code,sourcePolicy.version,sourcePin]);
  await q('INSERT INTO public.lf_capability_version_registry VALUES($1,$2,$3,$4::jsonb) ON CONFLICT DO NOTHING',[sourcePolicy.capability_code,sourcePolicy.version,sourcePin,js(sourceManifest)]);
  const manifest={code,source_contracts:sourceContracts,version:pack.version,effect:'READ_ONLY',provider:'saly.resolve_identity',provider_blob:paths.resolver[1],medium_provider:'saly.creative_item_context_medium_v3',medium_blob:paths.medium[1],consumer_operations:[op,profileOp],source:'PINNED_PG17_FIXTURE'};
  const pin=hash(js(manifest)),rev='sha256:'+pin;
  const desc={schema_version:'LF_SKILL_SELECTION_DESCRIPTOR_V1',domain:'CAPABILITY',tags:['UNIVERSAL'],description:'Resolve declared official source at bound context; preserve authority and restrictions',selection_evidence:[{kind:'PURPOSE',value:'Resolve the declared official source at bound context before consumption',source_section:'contract'},{kind:'ACTIVATION',value:'Select for admitted read-only source contracts with exact execution, source and context binding',source_section:'contract'},{kind:'BOUNDARY',value:'Reject undeclared sources, foreign business and version drift; no acquisition, approval or generation authority',source_section:'contract'}],capability_reference:code+'@0',capability_manifest_sha256:pin,native_spec_preparation:{next_action:'PREPARE_AND_INVOKE_SELECTED_NATIVE_SKILL_SPEC_BEFORE_PROFILE_OUTPUT',request_schema:'LF_PROFILE_NATIVE_SKILL_INVOKE_REQUEST_V1',required_input:['execution_id','request'],preparation_owner:'SELECTED_NATIVE_PROFILE',generic_auto_invoke:false}};
  await q('INSERT INTO public.lf_capability_current VALUES($1,$2,$3)',[code,manifest.version,pin]);
  await q('INSERT INTO public.lf_capability_version_registry VALUES($1,$2,$3,$4::jsonb)',[code,manifest.version,pin,js(manifest)]);
  await q('INSERT INTO public.lf_skill_catalog_v1(skill_code,description,required_operation,handler_fn,effect,input_required,status) VALUES($1,$2,$3,$4,$5,$6,$7)',[code,desc.description,profileOp,'lf_skill_h_source_resolution_ref_v1','READ_ONLY',['execution_id','request'],'READY']);
  await q('INSERT INTO public.lf_skill_selection_registry_v1 VALUES($1,$2::jsonb,$3,$4,$5,$6,NULL)',[code,js(desc),'CAPABILITY_REFERENCE','supabase://public.lf_skill_h_source_resolution_ref_v1',rev,'CURRENT']);
  // Install the exact pack handler, not a second test-only implementation.
  await db.exec(readFileSync(new URL('skills/source_resolution_ref/handler.sql',root),'utf8'));
  assert.equal(await v("SELECT has_function_privilege('service_role','public.lf_skill_h_source_resolution_ref_v1(jsonb)','EXECUTE') value"),false);
  // Consume the existing birth recipe, not a new semantic selector or guard.
  const birthRecipe=JSON.parse(source('birth')),semanticBirth=birthRecipe.items.find(x=>x.id==='BUSQUEDA_SEMANTICA');
  assert.equal(semanticBirth.source,'BASE');
  const semanticReady=()=>v('SELECT ('+semanticBirth.sql+') value FROM (SELECT $1::text code) a',[code]);
  assert.equal(await semanticReady(),true);
  await q('SAVEPOINT semantic_birth_incomplete');
  await q("UPDATE public.lf_skill_selection_registry_v1 SET descriptor=jsonb_set(descriptor,'{selection_evidence}', (SELECT jsonb_agg(e) FROM jsonb_array_elements(descriptor->'selection_evidence') e WHERE e->>'kind'<>'BOUNDARY')) WHERE skill_code=$1",[code]);
  assert.equal(await semanticReady(),false);
  await q('ROLLBACK TO SAVEPOINT semantic_birth_incomplete');
  assert.equal(await semanticReady(),true);
  const decision={selected_skill_codes:[code],reason:'Resolve full identity with its governed medium restrictions',evidence_refs:['fixture://identity/resolve'],review_mode:'CURRENT_CONTEXT_REVIEW',descriptor_revisions:{[code]:rev}};
  const policy={effect:'READ_ONLY',business:'SALY',skills:[code]},policyPin=hash(js(policy));
  await q('DELETE FROM c06_operation_policy_snapshot WHERE operation_code=$1',[op]);await q('INSERT INTO c06_operation_policy_snapshot VALUES($1,$2,$3::jsonb)',[op,policyPin,js(policy)]);
  const bind=async(id,req,item)=>{
   const resolved=await read(req);
   await q('INSERT INTO saly.creative_orders VALUES($1,$2::jsonb,$1)',[item,js({output_medium:req.medium})]);
   await q('INSERT INTO saly.creative_order_items VALUES($1,$1,$2::jsonb)',[item,js({output_medium:req.medium})]);
   for(const x of resolved) await q('INSERT INTO saly.creative_context_tokens VALUES($1,$2,$3)',[item,x.version_id,x.metadata.token_role??x.family]);
   await q("UPDATE public.lf_operation_execution SET manifest=jsonb_set(manifest,'{source_resolution_context}',$2::jsonb) WHERE execution_id=$1",[id,js({request:req,item_id:item,version_ids:resolved.map(x=>x.version_id),source_contract:sourceContracts[req.business]})]);
  };
  const p5='RESOLVER-FIXTURE-P5',home='RESOLVER-FIXTURE-HOME';
  await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,manifest) VALUES($1,$2,'IN_PROGRESS','SALY_P5','CREATIVE_PIECE',$3::jsonb)",[p5,op,js({business:'SALY',channel,operation_policy_snapshots:{capability_policy_sha:policyPin},skill_selection_decision:decision})]);
  await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,manifest) VALUES($1,$2,'IN_PROGRESS',$3,'PERFIL',$4::jsonb)",[home,profileOp,profile,js({router_profile_handoff:{literal_request:'Resolve Home B2B identity and medium restrictions',business:'SALY',channel}})]);
  const plan=await v('SELECT public.lf_profile_execution_plan_for_run_v1($1,$2::jsonb) value',[home,js(decision)]);
  assert.equal(plan.status,'READY',js(plan));assert.ok(plan.selection_receipt.subscription_observations.some(x=>x.skill_code===code));
  assert.equal((await v('SELECT public.lf_profile_skill_selection_run_bind_v1($1,$2::jsonb,$1) value',[home,js(decision)])).status,'BOUND');
  await bind(p5,p5Req,51);await bind(home,homeReq,52);
  // Positive control of existing medium policy using the same resolved set (not relabeling Home as APP).
  await bind('POSITIVE-CONTROL-APP',{...homeReq,channel:'APP',audience:'B2C',medium:'PROTOTIPO_APP'},53);
  const app=await v("SELECT saly.creative_item_context_medium_v3(53,'PROTOTIPO_APP') value");
  assert.equal(app.selected_count,53);assert.equal(app.omitted_count,4);
  const invoke=(id,req)=>v('SELECT public.lf_profile_skill_invoke_selected_v1($1,$2,$3,$4::jsonb,NULL) value',[id,channel,code,js({execution_id:id,request:req})]);
  let negative=0;
  negative+=await testLfScope({q,v,bind,home,homeReq,profileOp,profile,channel,sourceContract,lfContract});
  for(const [id,req,other] of [[p5,p5Req,homeReq],[home,homeReq,p5Req]]){
   for(const bad of [other,{...req,as_of:future},{...req,medium:'PROTOTIPO_APP'},{...req,purpose:'OTHER'},{...req,target:'OTHER'},{...req,operation_code:'OTHER'},{...req,source_ref:'drive://unadmitted'},{...req,business:'LF'}]){
    assert.equal((await invoke(id,bad)).status,'BLOCKED');negative++;
   }
  }
  // Reject policy drift before either consumer receives a completed read.
  await q("SAVEPOINT source_policy_drift");
  await q("UPDATE public.lf_capability_current SET manifest_sha256=$2 WHERE capability_code=$1",[sourcePolicy.capability_code,'0'.repeat(64)]);
  for(const [id,req] of [[p5,p5Req],[home,homeReq]]){assert.equal((await invoke(id,req)).status,'BLOCKED');negative++;}
  await q("ROLLBACK TO SAVEPOINT source_policy_drift");
  const results=[],matrices=[],policies=[],readbacks={};
  for(const [id,req,lane] of [[p5,p5Req,'P5'],[home,homeReq,'HOME']]){
   const done=await invoke(id,req);assert.equal(done.status,'COMPLETED',js(done).slice(0,3000));
   assert.deepEqual(done.output.source_contract,sourceContract);assert.deepEqual(done.output.resolved,baseline);assert.equal(done.output.generation_authorized,false);
   const projection=spawnSync('python3',[fileURLToPath(new URL('./saly_identity_matrix_candidate.py',import.meta.url)),'--verify'],{input:js(done.output.resolved),encoding:'utf8',maxBuffer:2*1024*1024});
   assert.equal(projection.status,0,projection.stderr);const matrix=JSON.parse(projection.stdout);
   matrices.push(matrix);
   const policy=spawnSync('python3',[fileURLToPath(new URL('./saly_identity_applicability_candidate.py',import.meta.url))],{input:js({lane,rows:done.output.resolved,selection:done.output.medium_selection,error:done.output.medium_error,request:{...req,purpose:'GENERAL'}}),encoding:'utf8',maxBuffer:2*1024*1024});
   assert.equal(policy.status,0,policy.stderr);policies.push(JSON.parse(policy.stdout));

   const replay=await invoke(id,req);assert.equal(replay.skill_run_id,done.skill_run_id);assert.equal(replay.replay,true);
    // R09: read the actual persisted invocation, not a constructed receipt.
   const persisted=await v("SELECT to_jsonb(i) value FROM public.lf_skill_invocation_v1 i WHERE skill_run_id=$1 AND parent_execution_id=$2 AND status='COMPLETED'",[done.skill_run_id,id]);
   assert.equal(persisted.evidence_ref,done.evidence_ref);assert.deepEqual(persisted.output,done.output);
   assert.equal(persisted.output.manifest_sha256,pin);assert.equal(persisted.parent_execution_id,id);
   const outputText=await v("SELECT output::text value FROM public.lf_skill_invocation_v1 WHERE skill_run_id=$1",[done.skill_run_id]);
   const inputText=await v("SELECT $1::jsonb::text value",[js({execution_id:id,request:req})]);
   assert.equal(hash(inputText),persisted.input_sha256);
   assert.equal(persisted.evidence_ref,'SKILLRUN:'+done.skill_run_id+':'+hash(outputText));
   readbacks[lane]={receipt:persisted,output_text:outputText,input_text:inputText,parent_execution_id:id,manifest_sha256:pin};
   if(lane==='P5'){
    // Historical pre-#8503 authorization, not current medium readback.
    const scope=done.output.medium_selection;assert.equal(scope.selected_count,0);assert.equal(scope.omitted_count,57);
    assert.equal(scope.omitted.filter(x=>x.reason==='MEDIO_NO_APLICA').length,53);
    assert.equal(scope.omitted.filter(x=>x.reason==='TOKEN_RETIRADO').length,2);
    assert.equal(scope.omitted.filter(x=>x.reason==='SIN_CLASIFICAR').length,2);
    assert.ok(source('p5').includes('def official_identity('));
    results.push({lane,receipt:done.skill_run_id,visible:57,generation:'BLOCKED',medium:scope.output_medium,selected:0,omitted:57,reason_counts:{MEDIO_NO_APLICA:53,TOKEN_RETIRADO:2,SIN_CLASIFICAR:2}});
   }else{
    const record=JSON.parse(source('home'));assert.equal(record.attestation,'NONE');
    assert.equal(done.output.medium_error,'SALY_MEDIUM_UNKNOWN');
    results.push({lane,receipt:done.skill_run_id,visible:57,generation:'BLOCKED',medium:req.medium,error:done.output.medium_error});
   }
  }
  assert.equal(new Set(results.map(x=>x.receipt)).size,2);
  await testPolicyRegistry(db,q,v,results,policies,matrices,[p5Req,homeReq],readbacks);
  console.log('SOURCE_RESOLUTION_REF_CANDIDATE_PASS '+js({skill_code:code,sourceContract,receipts:results.map(x=>x.receipt),blocked_before_read:negative,fixture_only:true}));
  assert.deepEqual(matrices[0],matrices[1]);
  console.log('SALY_IDENTITY_APPLICABILITY_CANDIDATE_PASS '+js({policies,existing_medium_authority:true,policy_only_fixture:true,production_write:false}));
  const matrix=matrices[0];
  console.log('SALY_IDENTITY_MATRIX_CANDIDATE_PASS '+js({lanes:results.map(x=>x.lane),rows:matrix.rows.length,color_codes:matrix.rows.filter(x=>x.family==='COLOR').length,unique_hex:Object.keys(matrix.palette).length,ordered_pairs:matrix.contrast.length,normal_pass:matrix.contrast.filter(x=>x.aa_normal).length,nontext_or_large_pass:matrix.contrast.filter(x=>x.aa_large_or_nontext).length,retired_dependency:matrix.rows.filter(x=>x.derivation_state==='RETIRADO_DEPENDENCIA').map(x=>x.code),both_generation_blocked:true,fixture_only:true,production_write:false}));
  assert.equal(await v("SELECT count(*)::int value FROM public.lf_skill_invocation_v1 WHERE skill_code=$1 AND status='COMPLETED'",[code]),2);
  // New source versions are resolved for NEW parents by the same skill and bindings,
  // while the exact historical receipts and old consumers remain untouched.
  await q('SAVEPOINT source_successor_context');
  const futureP5=p5+'-NEXT',futureHome=home+'-NEXT';
  await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,manifest) VALUES($1,$2,'IN_PROGRESS','SALY_P5','CREATIVE_PIECE',$3::jsonb)",[futureP5,op,js({business:'SALY',channel,operation_policy_snapshots:{capability_policy_sha:policyPin},skill_selection_decision:decision})]);
  await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,manifest) VALUES($1,$2,'IN_PROGRESS',$3,'PERFIL',$4::jsonb)",[futureHome,profileOp,profile,js({router_profile_handoff:{literal_request:'Resolve successor Home identity and medium restrictions',business:'SALY',channel}})]);
  const futurePlan=await v('SELECT public.lf_profile_execution_plan_for_run_v1($1,$2::jsonb) value',[futureHome,js(decision)]);
  assert.equal(futurePlan.status,'READY');assert.equal((await v('SELECT public.lf_profile_skill_selection_run_bind_v1($1,$2::jsonb,$1) value',[futureHome,js(decision)])).status,'BOUND');
  const successors=[];
  for(const [id,req,item,oldLane] of [[futureP5,{...p5Req,as_of:future},61,'P5'],[futureHome,{...homeReq,as_of:future},62,'HOME']]){
   await bind(id,req,item);
   const done=await invoke(id,req);assert.equal(done.status,'COMPLETED',js(done).slice(0,2000));
   assert.equal(done.output.resolved.length,59);assert.equal(done.output.resolved.find(x=>x.element_code==='fixture.identity.successor').value_json.value,'v2');
   assert.deepEqual(done.output.source_contract,sourceContract);assert.equal(done.output.generation_authorized,false);assert.equal(done.output.effect_authority,false);
   const prior=readbacks[oldLane],stored=await v("SELECT output::text value FROM public.lf_skill_invocation_v1 WHERE skill_run_id=$1",[prior.receipt.skill_run_id]);
   assert.equal(stored,prior.output_text);assert.notEqual(done.skill_run_id,prior.receipt.skill_run_id);
   successors.push({lane:oldLane,old_receipt:prior.receipt.skill_run_id,new_receipt:done.skill_run_id,old_rows:57,new_rows:59,generation_authorized:false});
  }
  await q('ROLLBACK TO SAVEPOINT source_successor_context');
  assert.equal(await v("SELECT count(*)::int value FROM public.lf_skill_invocation_v1 WHERE skill_code=$1 AND status='COMPLETED'",[code]),2);
  console.log('SOURCE_RESOLUTION_REF_HOMOLOGATION_PASS '+js({skill_code:code,version:manifest.version,semantic_birth_recipe:true,missing_boundary_rejected:true,successors,consumer_files_unchanged:true,fixture_only:true,operational_registration:false}));
  // Current official metadata readback (PR #8503 bebc7f4c). Preserve historical receipts.
  await q('SAVEPOINT saly_social_authority_current');
  const currentMetadata={
    "7": {
      "source": "GITHUB:PR3715:SALY_DS_V1_CANDIDATE",
      "applies_to": [
        "PROTOTIPO_APP",
        "REDES_SOCIALES"
      ],
      "token_role": "CTA",
      "white_text_usage": "WCAG_AA_NORMAL_TEXT_CONTRAST_VERIFIED_5_TO_1",
      "medium_provenance": "SALY_DS_V1_APP_CONFIRMED_ONLY",
      "approval_authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
      "valid_from_meaning": "REGISTRY_ACTIVATION_NOT_RETROACTIVE_DESIGN_APPROVAL",
      "applies_to_proposed": [],
      "approval_date_local": "2026-11-18",
      "medium_authorizations": [
        {
          "medium": "REDES_SOCIALES",
          "authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
          "decided_at": "2026-12-29T18:46:00-05:00",
          "metadata_previous_sha256": "4954758fc8921ff2b36693e879948fb7994eda79a0f7e1fb2a5d7c22939c1c82"
        }
      ]
    },
    "8": {
      "source": "LIBRARY:Identidad de Marca SALY.png",
      "applies_to": [
        "PROTOTIPO_APP",
        "REDES_SOCIALES"
      ],
      "token_role": "MARCA",
      "white_text_usage": "NOT_APPROVED_FOR_WHITE_TEXT_CTA",
      "medium_provenance": "SALY_DS_V1_APP_CONFIRMED_ONLY",
      "approval_authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
      "valid_from_meaning": "REGISTRY_ACTIVATION_NOT_RETROACTIVE_DESIGN_APPROVAL",
      "applies_to_proposed": [
        "REDES_SOCIALES",
        "IMPRESION",
        "PAPEL"
      ],
      "approval_date_local": "2026-11-18",
      "medium_authorizations": [
        {
          "medium": "REDES_SOCIALES",
          "authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
          "decided_at": "2026-12-29T18:46:00-05:00",
          "metadata_previous_sha256": "3200f50fea03a28dc9cc8a1691db95a344e4f34a196c96743365a5a4df17f3d7"
        }
      ]
    },
    "67": {
      "applies_to": [
        "PROTOTIPO_APP",
        "REDES_SOCIALES"
      ],
      "token_role": "TEXTO",
      "source_path": "tokens.color.ink.navy.900",
      "conflict_note": "NONE",
      "raw_value_type": "string",
      "source_payload": {
        "type": "color",
        "usage": "Texto principal y cifras",
        "value": "#081631",
        "status": "candidate"
      },
      "source_git_blob": "551469ed451f60af43e874c4688451a210a82dc1",
      "medium_provenance": "SALY_DS_V1_APP_CONFIRMED_ONLY",
      "approval_authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
      "valid_from_meaning": "REGISTRY_ACTIVATION_NOT_RETROACTIVE_DESIGN_APPROVAL",
      "applies_to_proposed": [
        "REDES_SOCIALES",
        "IMPRESION",
        "PAPEL"
      ],
      "approval_date_local": "2026-11-24",
      "medium_authorizations": [
        {
          "medium": "REDES_SOCIALES",
          "authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
          "decided_at": "2026-12-29T18:46:00-05:00",
          "metadata_previous_sha256": "66b464df9e37faa9aac59c9e7a204d01ca857205faf225b78688f28a62dbc4e0"
        }
      ],
      "derived_from_version_id": 11
    },
    "68": {
      "applies_to": [
        "PROTOTIPO_APP",
        "REDES_SOCIALES"
      ],
      "token_role": "SUPERFICIE_BASE",
      "source_path": "tokens.color.surface.white",
      "conflict_note": "NONE",
      "raw_value_type": "string",
      "source_payload": {
        "type": "color",
        "usage": "Card protagonista y superficies",
        "value": "#FFFFFF",
        "status": "candidate"
      },
      "source_git_blob": "551469ed451f60af43e874c4688451a210a82dc1",
      "medium_provenance": "SALY_DS_V1_APP_CONFIRMED_ONLY",
      "approval_authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
      "valid_from_meaning": "REGISTRY_ACTIVATION_NOT_RETROACTIVE_DESIGN_APPROVAL",
      "applies_to_proposed": [
        "REDES_SOCIALES",
        "IMPRESION",
        "PAPEL"
      ],
      "approval_date_local": "2026-11-24",
      "medium_authorizations": [
        {
          "medium": "REDES_SOCIALES",
          "authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
          "decided_at": "2026-12-29T18:46:00-05:00",
          "metadata_previous_sha256": "ba3df962acf234093fbec3d2199e333f7bea9540ff8d16f113b873d39d81686d"
        }
      ],
      "derived_from_version_id": 12
    },
    "71": {
      "applies_to": [
        "PROTOTIPO_APP",
        "REDES_SOCIALES"
      ],
      "token_role": "TEXTO",
      "source_path": "tokens.color.ink.gray.600",
      "conflict_note": "NONE",
      "raw_value_type": "string",
      "source_payload": {
        "type": "color",
        "usage": "Texto secundario",
        "value": "#5C6577",
        "status": "candidate"
      },
      "source_git_blob": "551469ed451f60af43e874c4688451a210a82dc1",
      "medium_provenance": "SALY_DS_V1_APP_CONFIRMED_ONLY",
      "approval_authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
      "valid_from_meaning": "REGISTRY_ACTIVATION_NOT_RETROACTIVE_DESIGN_APPROVAL",
      "applies_to_proposed": [
        "REDES_SOCIALES",
        "IMPRESION",
        "PAPEL"
      ],
      "approval_date_local": "2026-11-24",
      "medium_authorizations": [
        {
          "medium": "REDES_SOCIALES",
          "authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
          "decided_at": "2026-12-29T18:46:00-05:00",
          "metadata_previous_sha256": "61ac9b1f994b164c15f38a53b551d64bbc73847d1a219db13089c159d7a23e8d"
        }
      ],
      "derived_from_version_id": 15
    },
    "74": {
      "applies_to": [
        "PROTOTIPO_APP",
        "REDES_SOCIALES"
      ],
      "token_role": "CTA",
      "source_path": "tokens.semantic.color.action.primary.text",
      "conflict_note": "NONE",
      "raw_value_type": "string",
      "source_payload": {
        "alias": "{color.surface.white}",
        "status": "CANDIDATO"
      },
      "source_git_blob": "551469ed451f60af43e874c4688451a210a82dc1",
      "medium_provenance": "SALY_DS_V1_APP_CONFIRMED_ONLY",
      "approval_authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
      "valid_from_meaning": "REGISTRY_ACTIVATION_NOT_RETROACTIVE_DESIGN_APPROVAL",
      "applies_to_proposed": [],
      "approval_date_local": "2026-11-24",
      "medium_authorizations": [
        {
          "medium": "REDES_SOCIALES",
          "authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
          "decided_at": "2026-12-29T18:46:00-05:00",
          "metadata_previous_sha256": "8fd2990398102333dad219b867ff44c92e71712b3d0c08005990b7a34d00183c"
        }
      ],
      "derived_from_version_id": 22
    },
    "75": {
      "applies_to": [
        "PROTOTIPO_APP",
        "REDES_SOCIALES"
      ],
      "token_role": "TEXTO",
      "source_path": "tokens.semantic.color.text.primary",
      "conflict_note": "NONE",
      "raw_value_type": "string",
      "source_payload": {
        "alias": "{color.ink.navy.900}",
        "status": "CANDIDATO"
      },
      "source_git_blob": "551469ed451f60af43e874c4688451a210a82dc1",
      "medium_provenance": "SALY_DS_V1_APP_CONFIRMED_ONLY",
      "approval_authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
      "valid_from_meaning": "REGISTRY_ACTIVATION_NOT_RETROACTIVE_DESIGN_APPROVAL",
      "applies_to_proposed": [
        "REDES_SOCIALES",
        "IMPRESION",
        "PAPEL"
      ],
      "approval_date_local": "2026-11-24",
      "medium_authorizations": [
        {
          "medium": "REDES_SOCIALES",
          "authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
          "decided_at": "2026-12-29T18:46:00-05:00",
          "metadata_previous_sha256": "bac479e5dfa0fee3814a8bc562dbacbd3311ad191fb8a6e25c5c58c4acac4d4f"
        }
      ],
      "derived_from_version_id": 23
    },
    "76": {
      "applies_to": [
        "PROTOTIPO_APP",
        "REDES_SOCIALES"
      ],
      "token_role": "TEXTO",
      "source_path": "tokens.semantic.color.text.secondary",
      "conflict_note": "NONE",
      "raw_value_type": "string",
      "source_payload": {
        "alias": "{color.ink.gray.600}",
        "status": "CANDIDATO"
      },
      "source_git_blob": "551469ed451f60af43e874c4688451a210a82dc1",
      "medium_provenance": "SALY_DS_V1_APP_CONFIRMED_ONLY",
      "approval_authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
      "valid_from_meaning": "REGISTRY_ACTIVATION_NOT_RETROACTIVE_DESIGN_APPROVAL",
      "applies_to_proposed": [
        "REDES_SOCIALES",
        "IMPRESION",
        "PAPEL"
      ],
      "approval_date_local": "2026-11-24",
      "medium_authorizations": [
        {
          "medium": "REDES_SOCIALES",
          "authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
          "decided_at": "2026-12-29T18:46:00-05:00",
          "metadata_previous_sha256": "3498f99bc3bcefb0bc2d5a9236b6b69b36f0c319cb1e5dd419a9f511b2ed75df"
        }
      ],
      "derived_from_version_id": 24
    },
    "77": {
      "applies_to": [
        "PROTOTIPO_APP",
        "REDES_SOCIALES"
      ],
      "token_role": "SUPERFICIE_BASE",
      "source_path": "tokens.semantic.color.surface.page",
      "conflict_note": "NONE",
      "raw_value_type": "string",
      "source_payload": {
        "alias": "{color.surface.white}",
        "status": "CANDIDATO"
      },
      "source_git_blob": "551469ed451f60af43e874c4688451a210a82dc1",
      "medium_provenance": "SALY_DS_V1_APP_CONFIRMED_ONLY",
      "approval_authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
      "valid_from_meaning": "REGISTRY_ACTIVATION_NOT_RETROACTIVE_DESIGN_APPROVAL",
      "applies_to_proposed": [
        "REDES_SOCIALES",
        "IMPRESION",
        "PAPEL"
      ],
      "approval_date_local": "2026-11-24",
      "medium_authorizations": [
        {
          "medium": "REDES_SOCIALES",
          "authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
          "decided_at": "2026-12-29T18:46:00-05:00",
          "metadata_previous_sha256": "7c82f90661544e7f279fb195351592a7d43e5996abba85a37fd38bbbe56e6567"
        }
      ],
      "derived_from_version_id": 25
    },
    "78": {
      "applies_to": [
        "PROTOTIPO_APP",
        "REDES_SOCIALES"
      ],
      "token_role": "SUPERFICIE_BASE",
      "source_path": "tokens.semantic.color.surface.card",
      "conflict_note": "NONE",
      "raw_value_type": "string",
      "source_payload": {
        "alias": "{color.surface.white}",
        "status": "CANDIDATO"
      },
      "source_git_blob": "551469ed451f60af43e874c4688451a210a82dc1",
      "medium_provenance": "SALY_DS_V1_APP_CONFIRMED_ONLY",
      "approval_authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
      "valid_from_meaning": "REGISTRY_ACTIVATION_NOT_RETROACTIVE_DESIGN_APPROVAL",
      "applies_to_proposed": [
        "REDES_SOCIALES",
        "IMPRESION",
        "PAPEL"
      ],
      "approval_date_local": "2026-11-24",
      "medium_authorizations": [
        {
          "medium": "REDES_SOCIALES",
          "authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
          "decided_at": "2026-12-29T18:46:00-05:00",
          "metadata_previous_sha256": "a1c9bc8afca5b8256afad63999dd1605ceb2092ea8d54901148a851a031d66bf"
        }
      ],
      "derived_from_version_id": 26
    },
    "86": {
      "applies_to": [
        "PROTOTIPO_APP",
        "REDES_SOCIALES"
      ],
      "token_role": "TIPOGRAFIA_FAMILIA",
      "source_path": "tokens.typography.font.family.base",
      "conflict_note": "NONE",
      "raw_value_type": "string",
      "source_payload": {
        "value": "Inter, system-ui, sans-serif",
        "status": "CANDIDATO"
      },
      "source_git_blob": "551469ed451f60af43e874c4688451a210a82dc1",
      "medium_provenance": "SALY_DS_V1_APP_CONFIRMED_ONLY",
      "approval_authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
      "valid_from_meaning": "REGISTRY_ACTIVATION_NOT_RETROACTIVE_DESIGN_APPROVAL",
      "applies_to_proposed": [
        "REDES_SOCIALES",
        "IMPRESION",
        "PAPEL"
      ],
      "approval_date_local": "2026-11-24",
      "medium_authorizations": [
        {
          "medium": "REDES_SOCIALES",
          "authority": "OWNER_EXPLICIT_CHAT_CONFIRMATION",
          "decided_at": "2026-12-29T18:46:00-05:00",
          "metadata_previous_sha256": "d1ca87f810ad154908575a87f44ff22d1a61f55f5833eaa31a400a3454e77bf9"
        }
      ],
      "derived_from_version_id": 34
    }
  };
  const authorizedIds=Object.keys(currentMetadata).map(Number).sort((a,b)=>a-b);
  assert.equal(authorizedIds.length,11);
  // Remove only the synthetic precedence probes for this current-source fixture.
  await q('DELETE FROM saly.identity_versions WHERE element_id IN (3000,3001)');
  for(const [id,metadata] of Object.entries(currentMetadata)){
   assert.deepEqual(metadata.applies_to,['PROTOTIPO_APP','REDES_SOCIALES']);
   await q('UPDATE saly.identity_versions SET metadata=$2::jsonb WHERE id=$1',[Number(id),js(metadata)]);
  }
  const latest='2026-12-29T23:50:00Z';
  const latestP5={...p5Req,as_of:latest},latestHome={...homeReq,as_of:latest};
  const newP5=p5+'-CURRENT',newHome=home+'-CURRENT';
  await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,manifest) VALUES($1,$2,'IN_PROGRESS','SALY_P5','CREATIVE_PIECE',$3::jsonb)",[newP5,op,js({business:'SALY',channel,operation_policy_snapshots:{capability_policy_sha:policyPin},skill_selection_decision:decision})]);
  await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,manifest) VALUES($1,$2,'IN_PROGRESS',$3,'PERFIL',$4::jsonb)",[newHome,profileOp,profile,js({router_profile_handoff:{literal_request:'Resolve current Home B2B identity and medium restrictions',business:'SALY',channel}})]);
  assert.equal((await v('SELECT public.lf_profile_execution_plan_for_run_v1($1,$2::jsonb) value',[newHome,js(decision)])).status,'READY');
  assert.equal((await v('SELECT public.lf_profile_skill_selection_run_bind_v1($1,$2::jsonb,$1) value',[newHome,js(decision)])).status,'BOUND');
  const currentResults=[];
  for(const [id,req,item,lane] of [[newP5,latestP5,71,'P5'],[newHome,latestHome,72,'HOME']]){
   await bind(id,req,item);
   const done=await invoke(id,req);
   assert.equal(done.status,'COMPLETED',js(done).slice(0,2000));
   assert.equal(done.output.resolved.length,57);
   assert.equal(done.output.generation_authorized,false);assert.equal(done.output.effect_authority,false);
   assert.deepEqual(done.output.source_contract,sourceContract);
   const actual=done.output.resolved.filter(x=>x.metadata.applies_to?.includes('REDES_SOCIALES')).map(x=>x.version_id).sort((a,b)=>a-b);
   assert.deepEqual(actual,authorizedIds);
   assert.ok(done.output.resolved.every(x=>!['WEB','IMPRESION','PAPEL'].some(m=>x.metadata.applies_to?.includes(m))));
   if(lane==='P5'){
    const scope=done.output.medium_selection;
    assert.equal(scope.selected_count,11);assert.equal(scope.omitted_count,46);
    assert.deepEqual(scope.selected.map(x=>x.version_id).sort((a,b)=>a-b),authorizedIds);
    assert.equal(scope.omitted.filter(x=>x.reason==='MEDIO_NO_APLICA').length,42);
    assert.equal(scope.omitted.filter(x=>x.reason==='TOKEN_RETIRADO').length,2);
    assert.equal(scope.omitted.filter(x=>x.reason==='SIN_CLASIFICAR').length,2);
   }else assert.equal(done.output.medium_error,'SALY_MEDIUM_UNKNOWN');
   const stored=await v("SELECT output::text value FROM public.lf_skill_invocation_v1 WHERE skill_run_id=$1",[readbacks[lane].receipt.skill_run_id]);
   assert.equal(stored,readbacks[lane].output_text);
   const replay=await invoke(id,req);assert.equal(replay.skill_run_id,done.skill_run_id);assert.equal(replay.replay,true);
   currentResults.push({lane,receipt:done.skill_run_id,selected:done.output.medium_selection?.selected_count??0,omitted:done.output.medium_selection?.omitted_count??57,medium_error:done.output.medium_error,generation_authorized:false,effect_authority:false});
  }
  console.log('SOURCE_RESOLUTION_REF_CURRENT_SOCIAL_PASS '+js({source:'PR#8503@bebc7f4c; Supabase RO metadata',authorizedIds,currentResults,history_preserved:true,fixture_only:true}));
  await q('ROLLBACK TO SAVEPOINT saly_social_authority_current');
  assert.equal(await v("SELECT count(*)::int value FROM public.lf_skill_invocation_v1 WHERE skill_code=$1 AND status='COMPLETED'",[code]),2);
  const next={...manifest,version:'0.4.0'},nextPin=hash(js(next));
  await q('INSERT INTO public.lf_capability_version_registry VALUES($1,$2,$3,$4::jsonb)',[code,next.version,nextPin,js(next)]);await q("UPDATE public.lf_capability_current SET version='0.4.0',manifest_sha256=$2 WHERE capability_code=$1",[code,nextPin]);
  for(const [id,req] of [[p5,p5Req],[home,homeReq]]){const r=await invoke(id,req);assert.equal(r.status,'BLOCKED');assert.notEqual(r.replay,true);negative++;}
  const renderer=source('renderer');assert.ok(renderer.includes('("Inter", 400)')&&renderer.includes('("Inter", 700)')&&!renderer.includes('("Inter", 600)'));
  const logo=snapshot.sources.brand_logo.value;assert.equal(logo.approval_status,'APPROVED');
  console.log('SALY_COMMON_RESOLVER_SCOPE_CANDIDATE_PASS '+js({results,same_source:true,visible_count:57,identity_md5:snapshot.sources.identity_approved.jsonb_md5,scope_md5:'2f44b7daae49b3e4b84c5f235f3bee3e',precedence_checks:4,new_context_count:59,old_context_count:57,history_preserved:true,negative_cases:negative,app_positive_control:{selected:app.selected_count,omitted:app.omitted_count},resources:{logo_ref_existing:true,chat_renderer_pinned_weights:[400,700],font_bytes_verified:false},fixture_only:true,production_write:false,production_generation:false,qualification:false}));
 }finally{await q('ROLLBACK TO SAVEPOINT saly_resolver_candidate');}
 assert.equal(await v("SELECT to_regclass('saly.identity_versions')::text value"),null);
 console.log('SALY_COMMON_RESOLVER_ROLLBACK_PASS');
}
