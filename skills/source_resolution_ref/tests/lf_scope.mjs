import assert from 'node:assert/strict';
const js=JSON.stringify;
export async function testLfScope({q,v,bind,home,homeReq,profileOp,profile,channel,sourceContract,lfContract}) {
 let negative=0;
  // LF candidate: same manifest-bound handler and source resolver, no medium authority.
  const lf='RESOLVER-FIXTURE-LF',lfReq={...homeReq,business:'LF',project:'LF',medium:'WEB',purpose:'IDENTITY_READ_ONLY'};
  await q("INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,target_code,target_type,manifest) VALUES($1,$2,'IN_PROGRESS',$3,'PERFIL',$4::jsonb)",[lf,profileOp,profile,js({router_profile_handoff:{literal_request:'Resolve LF identity read only',business:'LF',channel}})]);
  await bind(lf,lfReq,54);
  const invokeHandler=(id,req)=>v('SELECT public.lf_skill_h_source_resolution_ref_v1($1::jsonb) value',[js({execution_id:id,request:req})]);
  const lfResult=await invokeHandler(lf,lfReq);assert.equal(lfResult.status,'COMPLETED',js(lfResult));assert.equal(lfResult.resolved.length,109);assert.deepEqual(lfResult.source_contract,lfContract);assert.equal(lfResult.medium_selection.selected_count,0);assert.equal(lfResult.medium_selection.omitted_count,109);assert.ok(lfResult.medium_selection.omitted.every(x=>x.reason==='SIN_CLASIFICAR'));assert.ok(lfResult.resolved.every(x=>!('applies_to' in x.metadata)));assert.equal(lfResult.generation_authorized,false);
  for(const [id,req,foreign] of [[lf,lfReq,sourceContract],[home,homeReq,lfContract]]){
    await q('SAVEPOINT crossed_source_contract');
    await q("UPDATE public.lf_operation_execution SET manifest=jsonb_set(manifest,'{source_resolution_context,source_contract}',$2::jsonb) WHERE execution_id=$1",[id,js(foreign)]);
    assert.equal((await invokeHandler(id,req)).status,'BLOCKED');negative++;
    await q('ROLLBACK TO SAVEPOINT crossed_source_contract');
  }
  assert.equal((await invokeHandler(lf,{...lfReq,project:'SALY-001'})).status,'BLOCKED');negative++;
  assert.equal((await invokeHandler(home,{...homeReq,project:'LF'})).status,'BLOCKED');negative++;
  console.log('SOURCE_RESOLUTION_REF_LF_READ_ONLY_PASS '+js({rows:109,selected:0,unclassified:109,crossed_contracts_rejected:2,crossed_projects_rejected:2,fixture_only:true,registration:false,real_invocation:false}));

 return negative;
}
