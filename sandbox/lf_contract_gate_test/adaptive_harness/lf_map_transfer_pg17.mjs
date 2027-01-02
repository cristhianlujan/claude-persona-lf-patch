// The reference supplies topology, never authority. Insert metadata in the
// same isolated tables used by the map fixture. Do not import old receipts.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {checkReport,profile,review,skill,matched} from './lf_profile_chain_fixture_pg17.mjs';

const fixture=()=>JSON.parse(readFileSync('profiles/process_architect/references/upload_batch_readback.json','utf8'));
function testRows(ref) {
  return {
    screens:ref.screens.map(([screen_code,name,definition_status])=>({
      screen_code,name,definition_status,description:'Descripción de prueba para '+name,allowed_profiles:[]})),
    transitions:ref.transitions.map(([transition_code,from_state_code,to_state_code],i)=>({
      transition_code,from_state_code,to_state_code,entity_type:'UPLOAD_BATCH',action_code:'ACTION_'+i,
      required_permission_code:i%3?'TEST_PERMISSION_'+i:null,requires_comment:i%4===0,
      audit_required:true,requires_idempotency_key:i%2===1,status:'CANDIDATO'}))
  };
}

function testPolicy(ref) {
  // Explicit fixture assignments. No execution, route, owner or decision
  // authority is derived from screen ordering, allowed profiles or labels.
  const exceptions=new Set(['TR_LOAD_REJECT','TR_LOAD_RETURN','TR_LOAD_CANCEL_DRAFT',
    'TR_LOAD_CANCEL_UPLOADED','TR_LOAD_PROCESS_ERR']);
  const ends=new Set(['CANCELADO','RECHAZADO','PROCESADO_ERRORES','PROCESADO_OBSERVACIONES',
    'PROCESADO'].map(k=>'B2B_LOAD_'+k));
  return {
    decisions:[{node_id:'B2B_LOAD_PENDIENTE_APROBACION',default_to:'B2B_LOAD_DEVUELTO_CORRECCION'}],
    nodes:[...new Set(ref.transitions.flatMap(([,a,b])=>[a,b]))].map(id=>({
      id,kind:ends.has(id)?'END':id==='B2B_LOAD_BORRADOR'?'START':
        id==='B2B_LOAD_PENDIENTE_APROBACION'?'DECISION':'ACTIVITY',
      actor:'Rol de prueba',mode:'NOT_APPLICABLE',effect:'NONE',
      reason:'Estado del lote en el ejercicio local',fallback:'Solicitar contraste a la mesa de prueba'})),
    routes:Object.fromEntries(ref.transitions.map(([code])=>[code,exceptions.has(code)?'EXCEPTION':'NORMAL']))
  };
}

export async function qualifyMapGraph({db,parent,query,plan,prepareMap,invokeMap,recordMap,decision,
  insert,digest,read,d06,guard50,judge,runPack,snapshotFile}) {
  const ref=fixture(), input=snapshotFile?JSON.parse(readFileSync(snapshotFile,'utf8')):null;
  const rows=input?.output??testRows(ref);
  const knownPin=ref.receipts[0].digest;
  if (input) {
    assert.equal(input.pin,knownPin);
    assert.equal(await digest(rows),knownPin);
  }
  assert.deepEqual(rows.transitions.map(t=>[t.transition_code,t.from_state_code,t.to_state_code]),ref.transitions);
  assert.deepEqual(rows.screens.map(s=>[s.screen_code,s.name,s.definition_status]),ref.screens);
  await db.exec('SAVEPOINT graph_rows; DELETE FROM lf_ops.estados_transiciones; DELETE FROM lf_ops.pantallas');
  await db.query(`INSERT INTO lf_ops.pantallas SELECT 'B2B_CARGAS',screen_code,name,description,definition_status,allowed_profiles
    FROM jsonb_to_recordset($1::jsonb) r(screen_code text,name text,description text,definition_status text,allowed_profiles jsonb)`,
    [JSON.stringify(rows.screens)]);
  await db.query('INSERT INTO lf_ops.estados_transiciones SELECT * FROM jsonb_populate_recordset(null::lf_ops.estados_transiciones,$1::jsonb)',
    [JSON.stringify(rows.transitions)]);
  const modes=[];
  for (const [mode,scope,choice] of [
    ['explicit-unresolved',{target_type:'MODULE',resolution_status:'UNRESOLVED',target_hint:'LF B2B_CARGAS UPLOAD_BATCH'},decision],
    ['automatic-isolated',matched,null]
  ]) {
    await db.exec('SAVEPOINT graph_case');
    await prepareMap(scope,choice);
    assert.deepEqual((await plan(choice)).skills.map(x=>x.skill_code),[skill]);
    const result=await invokeMap();
    assert.equal(result.status,'COMPLETED',result.blocking_code);
    const {output,skill_run_id:run,evidence_ref:receipt}=result;
    const pin=await digest(output);
    if (input) assert.equal(pin,knownPin);
    assert.equal(receipt,'SKILLRUN:'+run+':'+pin);
    assert.equal((await invokeMap()).skill_run_id,run);
    const scopeDigest=await recordMap(result);
    assert.equal((await d06()).decision,'PRESERVE');
    const {candidate,native,missing_source}=runPack({receipt:result,graph_context:testPolicy(ref)});
    assert.equal(missing_source,'FAIL');
    assert.equal(native.status,'PASS');
    const support=c=>c.evidence_map.at(-1);
    const uri=support(candidate).source_ref;
    assert.deepEqual(support(candidate).supports.slice(0,2),['process.as_is','process.transitions']);
    assert.equal(uri,'supabase://public.lf_skill_invocation_v1/'+run);
    const positiveRefs=['fixture://scope',receipt,output.source_refs[1].ref];
    const evidenceSource=output.source_refs[1].ref;
    const contextOnly='references/upload_batch_readback.json#/transitions';
    // Same output, distinct invocation. The shared pin is not enough.
    const otherRun=modes[0]?.skill_run_id??(run+'-other');
    const otherReceipt='SKILLRUN:'+otherRun+':'+pin;
    assert.notEqual(otherRun,run);
    const compare=async(name,copy,refs,expected)=>{
      await db.exec('SAVEPOINT graph_probe');
      const hash=await digest(copy);
      const payload={profile_output:copy,raw_output_sha256:hash,candidate_digest:'sha256:'+hash};
      const pre=await guard50(payload);
      // Insert even rejected proposals in this savepoint to test later gates independently.
      await insert(50,'execute_profile',payload);
      const proposed=review(refs,hash,scopeDigest);
      const mid=await judge(proposed);
      await insert(70,'semantic_judge',proposed);
      const linked=await read(run);
      const post=await query("SELECT public.lf_profile_execution_trust_validation_v2($1,'report_output',$2::jsonb) value",
        [parent,{execution_id:parent,profile_code:profile,result:'PASS_REVIEWED_CURRENT_CONTEXT',
          no_write_performed:true,candidate_sha256:hash,scope_packet_sha256:scopeDigest}]);
      const observed={name,step50:pre.valid,step70:mid.valid,step80:post.valid,bound:linked.status,path:linked.supported_path};
      await db.exec('ROLLBACK TO graph_probe; RELEASE graph_probe');
      const valid50=expected||['only-entity','only-file','same-output-other-run-70','wrong-judge-entity',
        'wrong-judge-screen','wrong-judge-query'].includes(name);
      assert.deepEqual([observed.step50,observed.step70,observed.step80,observed.bound],
        [valid50,expected,expected,expected?'LINKED':'BLOCKED'],name);
      if(expected) assert.equal(observed.path,'process.transitions',name);
      return observed;
    };
    const cases=[];
    const extra=ref=>c=>c.evidence_map.unshift({source_ref:ref,supports:['process.as_is']});
    const transition=c=>c.process.transitions[0];
    const execRef=(c,ref)=>Object.assign(c.scenarios[0],{status:'EXECUTED',receipt_refs:[ref]});
    for(const [name,edit] of [
      ['wrong-origin',c=>transition(c).from=transition(c).to],
      ['wrong-target',c=>transition(c).to=transition(c).from],
      ['wrong-action',c=>transition(c).condition=transition(c).condition.replace(output.transitions[0].action_code,'OTHER_ACTION')],
      ['wrong-permission',c=>transition(c).condition+=' y permiso nuevo'],
      ['wrong-control',c=>transition(c).condition=transition(c).condition.replace(/auditoría (true|false)/,'auditoría omitida')],
      ['wrong-status',c=>transition(c).condition=transition(c).condition.replace('CANDIDATO','VIGENTE')],
      ['swapped-conditions',c=>{const [a,b]=c.process.transitions;[a.condition,b.condition]=[b.condition,a.condition]}],
      ['missing-transition',c=>c.process.transitions.pop()],
      ['extra-transition',c=>c.process.transitions.push({...transition(c)})],
      ['repeated-transition',c=>c.process.transitions[1]={...transition(c)}],
      ['owner-from-map',c=>support(c).supports.push('process.owner_role')],
      ['actor-from-map',c=>support(c).supports.push('process.nodes.1.actor')],
      ['map-as-rule',c=>c.process.decisions[0].rule_ref=uri],
      ['map-as-execution',c=>execRef(c,uri)],
      ['digest-as-execution',c=>execRef(c,receipt)],
      ['source-as-execution',c=>execRef(c,evidenceSource)],
      ['alias-as-execution',c=>execRef(c,' '+uri)],
      ['source-as-rule',c=>c.process.decisions[0].rule_ref=output.screens[0].source_ref],
      ['source-as-owner',c=>c.evidence_map.unshift({source_ref:evidenceSource,supports:['process.owner_role']})],
      ['source-as-description',c=>{support(c).supports=['process.transitions'];
        extra(output.source_refs[0].ref)(c);c.process.as_is='Descripción ajena a la proyección'}],
      ['false-warning',c=>c.risks[1]='Producción verificada'],
      ['missing-risk',c=>support(c).supports.push('risks.500')],
      ['foreign-transition',extra('supabase://lf_ops.estados_transiciones?entity_type=OTHER')],
      ['unknown-transition',extra(evidenceSource+'#MISSING')],
      ['screen-alias',extra('supabase://lf_ops/pantallas?module_code=OTHER')],
      ['case-alias',extra('Supabase://LF_OPS.PANTALLAS?module_code=OTHER')],
      ['receipt-query',extra('supabase://public.lf_skill_invocation_v1?skill_run_id=OTHER')],
      ['same-output-other-run-50',c=>{support(c).source_ref=otherReceipt}],
      ['receipt-whitespace',extra(' '+uri)],
      ['unbound-graph',c=>{support(c).source_ref=contextOnly}],
    ]){
      const copy=structuredClone(candidate);
      edit(copy);
      assert.notDeepEqual(copy,candidate,name);
      cases.push(await compare(name,copy,positiveRefs,false));
    }
    for(const [name,refs] of [
      ['only-entity',['fixture://scope',evidenceSource]],
      ['same-output-other-run-70',['fixture://scope',otherReceipt]],
      ['only-file',['fixture://scope',contextOnly]],
      ['wrong-judge-entity',[...positiveRefs,'supabase://lf_ops.estados_transiciones?entity_type=OTHER']],
      ['wrong-judge-screen',[...positiveRefs,output.source_refs[0].ref+'#MISSING']],
      ['wrong-judge-query',[...positiveRefs,'supabase://public/lf_skill_invocation_v1?skill_run_id=OTHER']]
    ]) cases.push(await compare(name,candidate,refs,false));
    for(const [name,edit] of [
      ['ordered',()=>{}],
      ['reordered',c=>c.process.transitions.reverse()],
      ['separate-simulation',c=>execRef(c,'fixture://separate-exercise')],
      ['other-description',c=>{support(c).supports=['process.transitions'];
        c.evidence_map.unshift({source_ref:'fixture://separate-scope',supports:['process.as_is']});
        c.process.as_is='Descripción propia de la segunda fuente'}],
      ['graph-only',c=>{support(c).supports=support(c).supports.filter(x=>x!=='process.as_is');
        c.evidence_map.unshift({source_ref:output.source_refs[0].ref,supports:['process.as_is']})}],
      ['additional-source',extra(output.transitions[0].source_ref)]
    ]){
      const copy=structuredClone(candidate);
      edit(copy);
      cases.push(await compare(name,copy,positiveRefs,true));
    }
    const hash=await digest(candidate);
    const payload={profile_output:candidate,raw_output_sha256:hash,candidate_digest:'sha256:'+hash};
    const delivery=await guard50(payload);assert.equal(delivery.valid,true,JSON.stringify(delivery));
    await insert(50,'execute_profile',payload);
    const confirmed=review(positiveRefs,hash,scopeDigest);
    const verdict=await judge(confirmed);assert.equal(verdict.valid,true,JSON.stringify([verdict,await read(run,confirmed)]));
    assert.equal((await read(run,confirmed)).status,'PRECHECK_LINKED');
    await insert(70,'semantic_judge',confirmed);
    const report=await checkReport(db,parent,profile,hash,scopeDigest);
    const linked=await read(run);
    assert.equal(linked.status,'LINKED');
    assert.equal(linked.supported_path,'process.transitions');
    assert.equal(linked.effect_authority,false);
    assert.equal(linked.candidate_sha256,hash);
    assert.equal(linked.output_sha256,pin);
    const {rows:saved}=await db.query(`SELECT step_order,evidence_payload
      FROM lf_operation_execution_steps WHERE execution_id=$1 AND status='STEP_PASS_WITH_EVIDENCE'
        AND step_order IN (40,50,70,80) ORDER BY step_order`,[parent]);
    const [s40,s50,s70,s80]=saved.map(row=>row.evidence_payload);
    assert.equal(s40.skill_execution_receipts[0].result.evidence_ref,receipt);
    assert.equal(await digest(s40.skill_execution_receipts[0].result.output),pin);
    assert.equal(support(s50.profile_output).source_ref,uri);
    assert.equal(await digest(s50.profile_output),hash);
    assert.ok(s70.semantic_judge_result.judge_v3_evidence.source_refs.includes(receipt));
    assert.equal(s70.semantic_judge_result.candidate_sha256,hash);
    assert.equal(s80.candidate_sha256,hash);
    const stagePins=await Promise.all(saved.map(async row=>({
      step:row.step_order,sha256:await digest(row.evidence_payload)})));
    modes.push({mode,stagePins,selection:result.selection_mode,source_matches_snapshot:pin===knownPin,
      screens:output.screens.length,transitions:output.transitions.length,mapWarnings:output.findings.length,
      native:native.status,missing_source,report,cases,...linked});
    await db.exec('ROLLBACK TO graph_case; RELEASE graph_case');
  }
  assert.equal(modes[0].output_sha256,modes[1].output_sha256);
  assert.notEqual(modes[0].skill_run_id,modes[1].skill_run_id);
  await db.exec('ROLLBACK TO graph_rows; RELEASE graph_rows');
  return modes;
}
