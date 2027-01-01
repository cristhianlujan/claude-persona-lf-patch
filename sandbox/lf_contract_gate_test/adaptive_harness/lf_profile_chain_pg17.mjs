// Isolated, prospective integration. PG17 retains one parent, invocation and
// selection receipt throughout each scenario. No network or operational writes.
import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {pathToFileURL,fileURLToPath} from 'node:url';
import {installProfile,matched,profile,selection,skill,review} from './lf_profile_chain_fixture_pg17.mjs';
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
const results=[];
try {
  const {plan,invoke,setScope,judge,query,pin,initial,selectorName,trustPin,pinNames}=await installProfile(db,parent);
  const insert=(order,id,payload)=>db.query(
    'INSERT INTO lf_operation_execution_steps(execution_id,step_id,status,evidence_payload,step_order) VALUES ($1,$2,$3,$4::jsonb,$5)',
    [parent,id,passed,payload,order]);
  const digest=data=>query("SELECT encode(sha256(convert_to($1::jsonb::text,'UTF8')),'hex') value",[data]);
  const read=(run,proposed=null)=>query('SELECT private.lf_profile_skill_consumption_v1($1,$2,$3::jsonb) value',[parent,run,proposed]);
  const d06=()=>query("SELECT private.lf_d06_validation_run_v1($1,'execute_profile','ENTER','{}','{}') value",[parent]);
  const input=receipts=>db.query("UPDATE lf_operation_execution_steps SET evidence_payload=jsonb_set(evidence_payload,'{skill_execution_receipts}',$1::jsonb) WHERE execution_id=$2 AND step_order=40",[JSON.stringify(receipts),parent]);

  await db.exec('BEGIN; SAVEPOINT before_candidate');
  await db.exec(sql('lf_map_scope_candidate_v1'));
  await db.exec(sql('lf_skill_consumption_candidate_v1'));
  await db.exec(sql('lf_skill_consumption_trust_candidate_v1'));
  await installD06(db);
  const d06Regression=await checkD06(db,{query,invoke},parent);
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
  for (const [mode,scope,choice,description] of [
    ['auto',matched,null,'Todo lote recibido se deriva a revisión manual antes de decidir su aceptación.'],
    ['explicit',{target_type:'MODULE',resolution_status:'UNRESOLVED',target_hint:'B2B_CARGAS / UPLOAD_BATCH'},selection,
      'Actualmente la mesa de operaciones revisa cada carga antes de su aceptación.']
  ]) {
    await db.exec('SAVEPOINT scenario');
    await setScope(scope);
    const selected=(await plan(choice)).skills;
    assert.deepEqual(selected.map(s=>s.skill_code),[skill]);
    const mapped=runPack({scope:selected[0].selection_evidence.map_scope,description});
    await db.query('INSERT INTO fixture_provider VALUES ($1::jsonb)',[mapped]);
    const result=await invoke(choice);
    assert.equal(result.status,'COMPLETED');
    assert.deepEqual(result.output,mapped);
    const run=result.skill_run_id;
    await input([{skill_code:skill,result}]);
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
    assert.equal(candidate.process.as_is,description);
    const hash=await digest(candidate);
    const payload={profile_output:candidate,raw_output_sha256:hash,candidate_digest:'sha256:'+hash};
    const refs=['fixture://scope',result.evidence_ref];
    // Keep the right invocation, same graph and a fresh matching 50/70 hash.
    // A statement from a different snapshot must still be refused.
    for (const [path,change] of [
      ['OUTPUT_USE_50_NOT_BOUND',p=>{p.process.as_is='Descripción observada en otra consulta.';}],
      ['OUTPUT_USE_50_NOT_BOUND',p=>{p.process.as_is=mapped.screens[0].definition_status;}],
      ['OUTPUT_USE_50_NOT_BOUND',p=>{p.evidence_map.at(-1).source_ref='fixture://other';}]
    ]) {
      await db.exec('SAVEPOINT counterexample');
      const other=structuredClone(candidate);
      change(other);
      const changed=await digest(other);
      await insert(50,'execute_profile',{profile_output:other,raw_output_sha256:changed,candidate_digest:'sha256:'+changed});
      const proposed=review(refs,changed);
      assert.ok((await read(run,proposed)).findings.includes(path));
      assert.equal((await judge(proposed)).valid,false);
      await db.exec('ROLLBACK TO counterexample; RELEASE counterexample');
    }
    await insert(50,'execute_profile',payload);
    const proposed=review(refs,hash);
    assert.equal((await judge(review(['fixture://scope'],hash))).valid,false);
    assert.equal((await read(run,proposed)).status,'PRECHECK_LINKED');
    assert.equal((await read(run)).status,'BLOCKED');
    const verdict=await judge(proposed);
    assert.equal(verdict.valid,true,JSON.stringify(verdict));
    await insert(70,'semantic_judge',proposed);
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
    results.push({mode,native_sha256:native.raw_output_sha256,...linked});
    await db.exec('ROLLBACK TO scenario; RELEASE scenario');
  }
  assert.notEqual(results[0].output_sha256,results[1].output_sha256);
  assert.notEqual(results[0].candidate_sha256,results[1].candidate_sha256);
  const attribution=await qualifyConsumption(db,{query,judge},parent);
  await db.exec('ROLLBACK TO before_candidate');
  assert.equal(await pin(selectorName),initial);
  assert.equal(await pin(pinNames.trust),trustPin);
  assert.equal(await query('SELECT count(*)::int value FROM lf_skill_invocation_v1'),0);
  assert.equal(await query("SELECT to_regprocedure('private.lf_profile_skill_consumption_v1(text,text,jsonb)') value"),null);
  await db.exec('ROLLBACK');
  console.log('LF_PROFILE_CHAIN_PG17_PASS',JSON.stringify({candidateRevision,d06Regression,attribution,results,rollback:true}));
} catch (err) {
  console.error(err.stack,err.where||'');
  process.exitCode=1;
} finally {
  await db.close();
}
