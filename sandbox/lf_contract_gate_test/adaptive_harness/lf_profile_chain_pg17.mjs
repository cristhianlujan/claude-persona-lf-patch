// Isolated, prospective integration. PG17 retains one parent, invocation and
// selection receipt throughout each scenario. No network or operational writes.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {pathToFileURL,fileURLToPath} from 'node:url';
import {installProfile,installMapProvider,matched,profile,selection,skill,review as makeReview,checkReport} from './lf_profile_chain_fixture_pg17.mjs';
import {qualifyMapGraph} from './lf_map_transfer_pg17.mjs';
import {qualifyConsumption} from './lf_skill_consumption_profiles_pg17.mjs';
import {installD06,checkD06,candidateRevision} from './lf_d06_revision_pg17.mjs';

const {PGlite}=await import(pathToFileURL(resolve(process.argv[2],'index.js')));
const db=new PGlite();
const parent='EXEC-PROFILE-GATE2-'+'A'.repeat(24);
const runPack=input=>JSON.parse(execFileSync('python3',
  ['-B',fileURLToPath(new URL('./lf_profile_chain_packs.py',import.meta.url))],
  {input:JSON.stringify(input),encoding:'utf8',timeout:10000}));
const sql=name=>readFileSync(new URL('./'+name+'.sql',import.meta.url),'utf8');
const passed='STEP_PASS_WITH_EVIDENCE';
const requested=process.argv[3]??'todos';
const targets=['procesos','ui','programacion','datos'];
try {
  assert.ok(requested==='todos'||targets.includes(requested),'Perfil de prueba desconocido');
  const context=await installProfile(db,parent);
  const {invoke,query,pin,initial,selectorName,trustPin,pinNames}=context;
  await db.exec('BEGIN; SAVEPOINT before_candidate');
  await db.exec(sql('lf_map_scope_candidate_v1'));
  await db.exec(sql('lf_skill_consumption_candidate_v1'));
  await db.exec(sql('lf_skill_consumption_trust_candidate_v1'));
  await installD06(db);
  const d06Regression=await checkD06(db,{query,invoke},parent);
  const attribution=[];
  let cases={results:[],refused:[],unbound:[]};
  for (const target of requested==='todos'?targets:[requested]) {
    if (target==='procesos') cases=await qualifyProcess(context);
    else attribution.push(...await qualifyConsumption(db,context,parent,target));
  }
  const {results,refused,unbound,graph}=cases;
  if (requested==='todos') assert.equal(attribution.length,4);
  await db.exec('ROLLBACK TO before_candidate');
  assert.equal(await pin(selectorName),initial);
  assert.equal(await pin(pinNames.invoke),'2b42adbcfe9368384198b80f462a7b7be3b974c8fc346af6a75c89ae27fb130b');
  assert.equal(await pin(pinNames.trust),trustPin);
  assert.equal(await query('SELECT count(*)::int value FROM lf_skill_invocation_v1'),0);
  assert.equal(await query("SELECT to_regprocedure('private.lf_profile_skill_consumption_v1(text,text,jsonb)') value"),null);
  await db.exec('ROLLBACK');
  console.log(requested==='todos'?'LF_PROFILE_CHAIN_PG17_PASS':'LF_PROFILE_CASE_PG17_PASS',
    JSON.stringify({requested,candidateRevision,d06Regression,attribution,results,refused,unbound,graph,rollback:true}));
} catch (err) {
  console.error(err.stack,err.where||'');
  process.exitCode=1;
} finally {
  await db.close();
}

async function qualifyProcess({query,plan,invoke,setScope,judge}) {
  const results=[];
  const insert=(order,id,payload)=>db.query(
    'INSERT INTO lf_operation_execution_steps(execution_id,step_id,status,evidence_payload,step_order) VALUES ($1,$2,$3,$4::jsonb,$5)',
    [parent,id,passed,payload,order]);
  const digest=data=>query("SELECT encode(sha256(convert_to($1::jsonb::text,'UTF8')),'hex') value",[data]);
  const read=(run,proposed=null)=>query('SELECT private.lf_profile_skill_consumption_v1($1,$2,$3::jsonb) value',[parent,run,proposed]);
  const d06=()=>query("SELECT private.lf_d06_validation_run_v1($1,'execute_profile','ENTER','{}','{}') value",[parent]);
  const input=receipts=>db.query("UPDATE lf_operation_execution_steps SET evidence_payload=jsonb_set(evidence_payload,'{skill_execution_receipts}',$1::jsonb) WHERE execution_id=$2 AND step_order=40",[JSON.stringify(receipts),parent]);

  await db.query("INSERT INTO plataforma.config_global VALUES ('NUCLEO',$1,'JSON','REAL',now(),$2::jsonb)",
    ['DELIVERABLE_REQUIRED:'+profile,{type:'process_map',version:3,collections:['process.nodes','process.transitions','process.decisions']}]);
  await db.query("UPDATE lf_operation_execution SET manifest=jsonb_set(manifest,'{router_profile_handoff,literal_request}',to_jsonb($1::text)) WHERE execution_id=$2",
    ['Revisar el mapa AS-IS de LF B2B_CARGAS / UPLOAD_BATCH',parent]);

  for (const target_type of ['PROCESS','RULE']) {
    await setScope({target_type,resolution_status:'UNRESOLVED'});
    assert.deepEqual((await plan(null)).skills,[]);
    for (const choice of [null,selection]) assert.equal((await invoke(choice)).status,'BLOCKED');
    assert.equal(await query('SELECT count(*)::int value FROM lf_skill_invocation_v1'),0);
  }
  // Use the published catalog, invoker, handler and two synthetic source
  // tables only for this flow. Preserve the earlier D06 and other profiles.
  await db.exec('SAVEPOINT map_provider');
  const {prepareMap,invokeMap,recordMap,decision,request}=await installMapProvider(db,parent);
  const screen=(code,module_code=matched.module_code)=>({
    target_type:'PANTALLA',resolution_status:'RESOLVED',resolved_screen_code:code,
    screen_selection_request:{literal_request:request,candidate_screens:[{screen_code:code,module_code}]},
    screen_selection_result:{decision:'SELECTED',selected_screen_code:code}
  });
  const first='B2B-CARGA-001',second='B2B-CARGA-002';
  const summary='B2B-CARGA-001: El operador registra el lote y lo envía a revisión.\n'+
    'B2B-CARGA-002: La mesa de operaciones revisa cada carga antes de su aceptación.';
  const correct='La mesa de operaciones revisa cada carga antes de su aceptación.';
  const guard50=payload=>query("SELECT public.lf_profile_execution_trust_validation_v2($1,'execute_profile',$2::jsonb) value",[parent,payload]);
  const project=(policy,code,data)=>query(
    "SELECT private.lf_process_map_use_v1($1::jsonb,$2,$3::jsonb) value",[policy,code,data]);
  const counts=()=>query(`SELECT jsonb_build_array((SELECT count(*) FROM lf_skill_invocation_v1),
      (SELECT count(*) FROM lf_profile_skill_selection_receipt_v1)) value`);
  const refused=[],unbound=[];
  for (const [name,scope,choice,change,code] of [
    ['foreign-auto',{...matched,...screen(second,'OTHER')},null,'','SKILL_NOT_SELECTED_BY_DB_POLICY'],
    ['foreign-explicit',{...matched,...screen(second,'OTHER')},decision,'','SKILL_APPLICABILITY_NOT_ATTESTED'],
    ['screen-absent',screen(second),decision,"DELETE FROM lf_ops.pantallas WHERE codigo='B2B-CARGA-002'",'MAP_OUTPUT_NOT_BOUND'],
    ['missing-description',screen(second),decision,"UPDATE lf_ops.pantallas SET descripcion=' ' WHERE codigo='B2B-CARGA-002'",'MAP_OUTPUT_NOT_BOUND'],
    ['duplicate',screen(second),decision,"INSERT INTO lf_ops.pantallas SELECT * FROM lf_ops.pantallas WHERE codigo='B2B-CARGA-002'",'MAP_SOURCE_ROW_INVALID'],
    ['no-transitions',matched,null,'DELETE FROM lf_ops.estados_transiciones','MAP_SOURCE_UNAVAILABLE_OR_BOUND'],
    ['contradictory-input',screen(second),decision,'','SKILL_APPLICABILITY_NOT_ATTESTED'],
    ['contradictory-parent',screen(second),decision,`UPDATE lf_operation_execution SET manifest=jsonb_set(
       manifest,'{router_profile_handoff,scope}','{"resolved_screen_code":"B2B-CARGA-001"}')`,'SKILL_APPLICABILITY_NOT_ATTESTED']
  ]) {
    await db.exec('SAVEPOINT invalid_map');
    await prepareMap(scope,choice);
    if (change) await db.exec(change);
    const blocked=await invokeMap(name==='contradictory-input'?{pantalla_codigo:first}:{});
    assert.equal(blocked.status,'BLOCKED',name+JSON.stringify(blocked));
    assert.equal(blocked.blocking_code,code,name);
    assert.equal((await counts())[1],0);
    assert.equal(await query("SELECT count(*)::int value FROM lf_skill_invocation_v1 WHERE status='COMPLETED'"),0);
    refused.push({name,code});
    await db.exec('ROLLBACK TO invalid_map; RELEASE invalid_map');
  }
  for (const [mode,scope,choice,expected] of [
    ['screen-explicit',screen(second),decision,correct],
    ['screen-auto',{...matched,...screen(second)},null,correct],
    ['module-auto',matched,null,summary],
    ['module-explicit',{target_type:'MODULE',resolution_status:'UNRESOLVED',target_hint:'B2B_CARGAS / UPLOAD_BATCH'},decision,summary],
    ['single-screen-module',matched,null,correct]
  ]) {
    await db.exec('SAVEPOINT scenario');
    if (mode==='single-screen-module') await db.exec("DELETE FROM lf_ops.pantallas WHERE codigo='B2B-CARGA-001'");
    await prepareMap(scope,choice);
    const selected=(await plan(choice)).skills;
    assert.deepEqual(selected.map(s=>s.skill_code),[skill]);
    const result=await invokeMap();
    assert.equal(result.status,'COMPLETED',JSON.stringify(result));
    const mapped=result.output,run=result.skill_run_id,use=result.map_use;
    assert.equal(use.as_is,expected);
    assert.equal(use.screen_code,expected===summary?null:second);
    const chosen=result.selection_receipt.selection_evidence;
    assert.equal(chosen.map_screen_code,scope.resolved_screen_code??null);
    assert.deepEqual(chosen.map_scope,selected[0].selection_evidence.map_scope);
    const projectMap=o=>project(chosen.map_scope,chosen.map_screen_code,o);
    const reordered=structuredClone(mapped);
    reordered.screens.reverse();
    reordered.transitions.reverse();
    assert.equal((await projectMap(reordered)).as_is,expected);
    assert.equal(use.output_sha256,await digest(mapped));
    assert.equal((await projectMap(reordered)).output_sha256,await digest(reordered));
    if (mode==='screen-explicit') {
      for (const [name,mutate] of [
        ['foreign-module',m=>{m.source_refs[0].ref='supabase://lf_ops.pantallas?module_code=OTHER';
            for(const s of m.screens) s.source_ref=m.source_refs[0].ref+'#'+s.screen_code;}],
        ['foreign-entity',m=>{m.transitions[1].entity_type='OTHER';}],
        ['altered-screen',m=>{m.screens[1].description='Descripción sustituida.';}],
        ['altered-transition',m=>{m.transitions[0].audit_required=false;}],
        ['foreign-screen-source',m=>{m.screens[1].source_ref=m.screens[0].source_ref;}],
        ['bad-digest',m=>{m.source_refs[1].sha256='f'.repeat(64);}],
        ['duplicate-code',m=>{m.screens.push(m.screens[1]);}]
      ]) {
        const changed=structuredClone(mapped); mutate(changed);
        assert.equal(await projectMap(changed),null,name);
        refused.push({name,code:'MAP_OUTPUT_NOT_BOUND'});
      }
    }
    // A later catalogue update may neither rewrite nor replace this receipt.
    await db.exec("UPDATE lf_ops.pantallas SET descripcion='Cambio posterior' WHERE codigo='B2B-CARGA-002'");
    const replay=await invokeMap();
    assert.equal(replay.replay,true);
    assert.equal(replay.skill_run_id,run);
    assert.deepEqual(replay.map_use,use);
    assert.deepEqual(replay.output,mapped);
    assert.deepEqual(await counts(),[1,1]);
    const scopeDigest=await recordMap(result);
    const review=(references,digest)=>makeReview(references,digest,scopeDigest);
    const enter=await d06();
    assert.equal(enter.decision,'PRESERVE',JSON.stringify(enter));
    assert.equal(enter.effect_authority,false);
    await db.exec('SAVEPOINT invalid');
    await input([{skill_code:skill,result:{}}]);
    assert.equal((await d06()).decision,'BLOQUEAR');
    await db.exec('ROLLBACK TO invalid; RELEASE invalid');
    const {candidate,native,missing_source}=runPack({receipt:result});
    assert.equal(native.status,'PASS');
    assert.equal(missing_source,'FAIL');
    assert.equal(candidate.process.as_is,expected);
    const hash=await digest(candidate);
    const payload={profile_output:candidate,raw_output_sha256:hash,candidate_digest:'sha256:'+hash};
    const refs=['fixture://scope',result.evidence_ref];
    const approval=await guard50(payload);
    assert.equal(approval.valid,true,JSON.stringify(approval));
    const supplemented=structuredClone(candidate);
    supplemented.evidence_map.push({source_ref:use.source_ref,supports:['process.as_is']},
      {source_ref:'fixture://LF/loading-policy',supports:['process.as_is']});
    const extraHash=await digest(supplemented);
    assert.equal((await guard50({profile_output:supplemented,raw_output_sha256:extraHash,
      candidate_digest:'sha256:'+extraHash})).valid,true);
    // Try the other screen with a fresh matching 50/70 digest. Also test
    // replacing the resolved scope after the invocation without changing 50.
    if (mode==='screen-explicit') {
      const reseal=async change=>{
        const altered=structuredClone(result);
        change(altered.selection_receipt.selection_evidence);
        const selection=altered.selection_receipt;
        await db.query('UPDATE lf_profile_skill_selection_receipt_v1 SET selection_evidence=$1::jsonb,selection_sha256=$2 WHERE skill_run_id=$3',
          [selection,await digest(selection),run]);
        await input([{skill_code:skill,result:altered}]);
      };
      for (const [name,alter] of [
        ['changed-revision',()=>reseal(c=>{c.descriptor_revision='gitblob:'+'c'.repeat(40);})],
        ['changed-refs',()=>reseal(c=>{c.evidence_refs=['fixture://foreign'];})],
        ['changed-source',()=>reseal(c=>{c.source_ref='fixture://foreign';})],
        ['changed-input',()=>setScope({...scope,target_hint:'Otro alcance'})],
        ...Object.entries({resolved_screen_code:first,module_code:'OTHER',entity_type:'OTHER'}).map(
          ([key,value])=>['parent-'+key,()=>db.query(`UPDATE lf_operation_execution
            SET manifest=jsonb_set(manifest,'{router_profile_handoff,scope}',$1::jsonb) WHERE execution_id=$2`,
            [{[key]:value},parent])]),
        ['wrong-inline-skill',()=>input([{skill_code:skill,result:{...result,skill_code:'OTHER'}}])],
        ['wrong-inline-profile',()=>input([{skill_code:skill,result:{...result,profile_code:'OTHER'}}])],
        ['inline-effect',()=>input([{skill_code:skill,result:{...result,effect_authorized:true}}])],
        ['inline-status',()=>input([{skill_code:skill,result,status:'BLOCKED'}])],
        ['scope-drift',()=>setScope(screen(first))],
        ['receipt-omission',async ()=>{
          await input([]);
          await db.query('DELETE FROM lf_profile_skill_selection_receipt_v1 WHERE skill_run_id=$1',[run]);
        }],
        ['receipt-duplication',()=>input([{skill_code:skill,result},{skill_code:skill,result}])],
        ['receipt-substitution',()=>input([{skill_code:skill,result:{...result,map_use:{...use,screen_code:first}}}])]
      ]) {
        await db.exec('SAVEPOINT evidence_drift');
        await alter();
        assert.equal((await guard50(payload)).valid,false,name);
        await insert(50,'execute_profile',payload);
        assert.equal((await judge(review(refs,hash))).valid,false,name);
        assert.equal((await read(run,review(refs,hash))).status,'BLOCKED',name);
        unbound.push({mode,name});
        await db.exec('ROLLBACK TO evidence_drift; RELEASE evidence_drift');
      }
    }
    for (const [name,change] of [
      ...(mode==='screen-explicit'?[
        ['mixed-screen',mapped.screens.find(s=>s.screen_code===first).source_ref],
        ['mixed-digest','SKILLRUN:'+run+':'+'f'.repeat(64)],
        ['mixed-uri','supabase://public.lf_skill_invocation_v1/OTHER'],
        ['mixed-alias','supabase://public/lf_skill_invocation_v1/OTHER']
      ].map(([name,source_ref])=>[name,p=>p.evidence_map.push({source_ref,supports:['process.as_is']})]):[]),
      ['unrelated',p=>{p.process.as_is='Descripción observada en otra consulta.';}],
      ['context-only',p=>{p.process.as_is=mapped.screens[0].definition_status;}],
      ['wrong-source',p=>{p.evidence_map.at(-1).source_ref='fixture://other';}],
      ...(!mode.startsWith('single')?[['first-screen',p=>{
        p.process.as_is=mapped.screens.find(s=>s.screen_code===first).description;
      }]]:[])
    ]) {
      await db.exec('SAVEPOINT counterexample');
      const other=structuredClone(candidate);
      change(other);
      const changed=await digest(other);
      const altered={profile_output:other,raw_output_sha256:changed,candidate_digest:'sha256:'+changed};
      const rejected=await guard50(altered);
      assert.equal(rejected.valid,false);
      assert.ok(rejected.details.hard_fails.includes('SKILL_OUTPUT_USE_50_NOT_BOUND'));
      // Bypass the first check in this savepoint to exercise the second one.
      await insert(50,'execute_profile',altered);
      const proposed=review(refs,changed);
      assert.ok((await read(run,proposed)).findings.includes('OUTPUT_USE_50_NOT_BOUND'));
      assert.equal((await judge(proposed)).valid,false);
      unbound.push({mode,name});
      await db.exec('ROLLBACK TO counterexample; RELEASE counterexample');
    }
    await insert(50,'execute_profile',payload);
    const proposed=review(refs,hash);
    assert.equal((await judge(review(['fixture://scope'],hash))).valid,false);
    assert.equal((await read(run,proposed)).status,'PRECHECK_LINKED');
    assert.equal((await read(run)).status,'BLOCKED');
    const verdict=await judge(proposed);
    assert.equal(verdict.valid,true,JSON.stringify(verdict));
    for (const path of ['source_refs','resolved_context_refs','context_resolution_valid','evidence_supported']) {
      const changed=structuredClone(proposed);
      const evidence=changed.semantic_judge_result.judge_v3_evidence;
      const list=evidence[path]??evidence.decision_checks[path].source_refs;
      list.push('SKILLRUN:'+run+':'+'0'.repeat(64));
      assert.equal((await judge(changed)).valid,false);
      assert.ok((await read(run,changed)).findings.includes('RECEIPT_70_NOT_BOUND'));
    }
    // Keep the accepted 50 and its own D06 decision. Exercise proposal,
    // forced readback and report separately inside a rolled-back savepoint.
    const useChecks=async () => {
      const base={execution_id:parent,profile_code:profile,result:'PASS_REVIEWED_CURRENT_CONTEXT',
        no_write_performed:true,candidate_sha256:hash,scope_packet_sha256:scopeDigest};
      const reportValid=async output=>(await query(
        "SELECT public.lf_profile_execution_trust_validation_v2($1,'report_output',$2::jsonb) value",
        [parent,output])).valid;
      const reference='fixture://review/'+run;
      const changes=[
        ['bare',()=>{}],
        ['paired',(p,r,j,o)=>{p.semantic_review_receipt_ref=o.semantic_review_receipt_ref=reference;}],
        ['optional',(_p,r)=>{delete r.unsupported_claims; delete r.blocking_codes;}],
        ['context',(_p,_r,j)=>{j.decision_checks.constraints_preserved.source_refs=['fixture://scope'];}],
        ['different-review',(p,r,j,o)=>{p.semantic_review_receipt_ref=reference;o.semantic_review_receipt_ref=reference+'-other';}],
        ['orphan-review',(_p,_r,_j,o)=>o.semantic_review_receipt_ref=reference],
        ['lost-review',p=>p.semantic_review_receipt_ref=reference],
        ['empty-review',(p,r,j,o)=>{p.semantic_review_receipt_ref=o.semantic_review_receipt_ref=' ';}],
        ['text-flag',(_p,_r,_j,o)=>o.no_write_performed='true'],
        ['numeric-flag',(_p,_r,_j,o)=>o.no_write_performed=1],
        ['missing-support',p=>delete p.unsupported_claims],
        ['nested-block',(_p,r)=>r.blocking_codes=['CONFLICT']],
        ['nested-unsupported',(_p,r)=>r.unsupported_claims=['CONFLICT']],
        ['bad-verdict',(_p,r,j,o)=>{o.result=r.result.verdict=r.verdict='BLOCKED';}],
        ['evidence-block',(_p,_r,j)=>j.blocking_codes=['CONFLICT']],
        ['evidence-unsupported',(_p,_r,j)=>j.unsupported_claims=['CONFLICT']],
        ['model-call',(_p,r,j)=>{r.model_call_count=j.model_call_count=1;}],
        ['model-call-text',(_p,r,j)=>{j.model_call_count='0';}],
        ['independent',(_p,r,j)=>{r.producer_independence_proven=j.producer_independence_proven=true;}],
        ['wrong-role',(_p,r,j)=>{r.reviewer_is_producer=j.reviewer_is_producer=false;}],
        ['decision-negative',(_p,_r,j)=>j.decision_checks.constraints_preserved.result=false],
        ['decision-text',(_p,_r,j)=>j.decision_checks.claims_authorized.result='true'],
        ['counterfactual',(_p,_r,j)=>j.counterfactual_result='FAIL'],
        ['cross-citation',(_p,_r,j)=>j.decision_checks.materiality_handled_correctly.source_refs=['SKILLRUN:'+run+':'+'0'.repeat(64)]],
        ['invalid-router',(_p,_r,j)=>j.decision_checks.router_direct_consistency.applicability='BYPASS']
      ];
      const outcomes=[];
      for (const [name,change] of changes) {
        await db.exec('SAVEPOINT judge_scenario');
        // JSON isolates lists and hashes aliased by the constructor.
        const v=JSON.parse(JSON.stringify(proposed)),review=v.semantic_judge_result;
        const out={...base};
        change(v,review,review.judge_v3_evidence,out);
        const pre=(await read(run,v)).status;
        const step70=(await judge(v)).valid;
        await insert(70,'semantic_judge',v);
        const bound=(await read(run)).status;
        const step80=await reportValid(out);
        outcomes.push({name,pre,step70,bound,step80});
        await db.exec('ROLLBACK TO judge_scenario; RELEASE judge_scenario');
      }
      return outcomes;
    };
    const checks70=await useChecks();
    for (const row of checks70) {
      const valid=['bare','paired','optional','context'].includes(row.name);
      const reportOnly=['different-review','orphan-review','lost-review','text-flag','numeric-flag'].includes(row.name);
      assert.equal(row.step70,valid||reportOnly,row.name);
      assert.equal(row.pre,row.step70?'PRECHECK_LINKED':'BLOCKED',row.name);
      assert.equal(row.bound,row.step70?'LINKED':'BLOCKED',row.name);
      assert.equal(row.step80,valid,row.name);
    }
    await insert(70,'semantic_judge',proposed);
    const report=await checkReport(db,parent,profile,hash,scopeDigest);
    await db.query("UPDATE lf_operation_execution SET status='COMPLETED' WHERE execution_id=$1",[parent]);
    const linked=await read(run);
    assert.equal(linked.status,'LINKED',JSON.stringify(linked));
    assert.equal(linked.effect_authority,false);
    assert.equal(linked.candidate_sha256,hash);
    assert.equal(linked.output_sha256,await digest(mapped));
    assert.equal(linked.supported_path,'process.as_is');
    const rows=Object.values(await query("SELECT private.lf_profile_reviewed_execution_evidence_v1('reviewer',$1::jsonb) value",[{resolved_scope:parent}]));
    assert.deepEqual(rows.map(r=>r.step_order).sort(),[50,70]);
    assert.ok(rows.every(r=>r.candidate_sha256===hash));
    results.push({mode,report,checks70,mixed_review_rejections:4,screen_code:use.screen_code,source_ref:use.source_ref,as_is:use.as_is,replay:true,native_sha256:native.raw_output_sha256,...linked});
    await db.exec('ROLLBACK TO scenario; RELEASE scenario');
  }
  assert.equal(results[0].output_sha256,results[1].output_sha256);
  assert.equal(results[0].as_is,results[1].as_is);
  assert.notEqual(results[0].as_is,results[2].as_is);
  assert.notEqual(results[2].output_sha256,results[4].output_sha256);
  const graph=await qualifyMapGraph({db,parent,query,plan,prepareMap,invokeMap,recordMap,decision,
    insert,digest,read,d06,guard50,judge,runPack,snapshotFile:process.argv[4]});
  await db.exec('ROLLBACK TO map_provider; RELEASE map_provider');
  assert.equal(await query("SELECT to_regprocedure('public.lf_skill_h_lf_process_flow_map_v1(jsonb)') value"),null);
  return {results,refused,unbound,graph};
}
