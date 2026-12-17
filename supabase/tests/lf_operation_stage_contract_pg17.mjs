import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [repoPath, distribution] = process.argv.slice(2);
const repo = resolve(repoPath);
const { PGlite } = await import(pathToFileURL(join(distribution, 'index.js')));
const { pgcrypto } = await import(pathToFileURL(join(distribution, 'contrib', 'pgcrypto.js')));
const git = (args) => execFileSync('git',['-C',repo,...args],{encoding:'utf8'});
const migration = (suffix) => {
  const names = git(['ls-tree','--name-only','HEAD:supabase/migrations']).split(/\r?\n/);
  const candidates = names.filter((name) => name.endsWith('_'+suffix+'.sql'));
  assert.equal(candidates.length, 1, suffix);
  return git(['show','HEAD:supabase/migrations/'+candidates[0]]);
};
const db = new PGlite({extensions:{pgcrypto}});
const digest = 'a'.repeat(64);

try {
  const { rows:[engine] } = await db.query('SHOW server_version');
  assert.match(engine.server_version,/^17\./);
  const fixture = JSON.parse(await readFile(join(repo,'supabase/tests/fixtures/lf_evaluator_creator_fixture_v1.json'),'utf8'));
  await db.exec(fixture.setup);
  await db.exec(`CREATE SCHEMA private;
    CREATE ROLE supabase_read_only_user;
    CREATE TABLE private.lf_event_type_contracts_v2 (
      event_type text PRIMARY KEY, active boolean, contract_version int, contract_sha256 text
    );`);

  const harness = migration('lf_harness_lifecycle_generic_v1');
  for (const name of ['lf_lifecycle_stages_v1','lf_operation_step_stages_v1','lf_execution_pins_v1']) {
    const ddl = harness.match(new RegExp(`CREATE TABLE private\\.${name}\\([\\s\\S]*?\\n\\);|CREATE TABLE private\\.${name}\\([\\s\\S]*?\\);\\n`));
    assert.ok(ddl,name);
    await db.exec(ddl[0]);
  }
  for (const name of ['lf_sha256_jsonb_v1','lf_execution_pin_current_v1','lf_step_stage_v1','lf_step_contract_set_v1']) {
    const ddl = harness.match(new RegExp(`CREATE FUNCTION private\\.${name}\\b[\\s\\S]*?\\$fn\\$[\\s\\S]*?\\$fn\\$;`));
    assert.ok(ddl,name);
    await db.exec(ddl[0]);
  }
  const stages = harness.match(/INSERT INTO private\.lf_lifecycle_stages_v1 VALUES[\s\S]*?;/);
  assert.ok(stages);
  await db.exec(stages[0]);
  await db.exec(migration('lf_operation_stage_contract_readback_v1'));
  await db.exec(`INSERT INTO public.lf_operation_registry(operation_code,version,lifecycle_state_code)
    VALUES ('FIXTURE_LF','1','OP_CANDIDATE'),('FIXTURE_SALY','1','OP_CANDIDATE');
    INSERT INTO public.lf_operation_step_contracts(operation_code,step_id,step_order,execution_order,contract_code,status)
    VALUES ('FIXTURE_LF','begin',2,0,'STAGE-LF','ACTIVE'),('FIXTURE_LF','publish',1,100,'FUTURE-LF','ACTIVE'),
           ('FIXTURE_SALY','start',1,5,'STAGE-SALY','ACTIVE');
    INSERT INTO private.lf_operation_step_stages_v1 VALUES ('FIXTURE_LF','begin','E1'),('FIXTURE_SALY','start','E1');
    INSERT INTO private.lf_event_type_contracts_v2 VALUES ('FIXTURE_EVENT',true,1,repeat('a',64));
    INSERT INTO public.lf_operation_contracts(operation_code,contract_code,contract_sha,allowed,status)
    VALUES ('FIXTURE_LF','OVERALL-LF',repeat('b',64),jsonb_build_object('lifecycle',jsonb_build_object('domain','LF','events',
      jsonb_build_array(jsonb_build_object('step_id','begin','event_code','FIXTURE_EVENT','event_contract_sha256',repeat('a',64))))),'ACTIVE_ENFORCEMENT');
    INSERT INTO public.lf_operation_execution(execution_id,operation_code,status,manifest)
    VALUES ('FIXTURE-HISTORY','FIXTURE_LF','COMPLETED','{}');`);
  const resolveStage = async (p) => (await db.query(
    'SELECT private.lf_operation_stage_contract_readback_v1($1) AS value',
    [{schema_version:'LF_OPERATION_STAGE_QUERY_V1',mode:'CURRENT',...p}])).rows[0].value;
  const first = await resolveStage({request_ref:'request-lf',operation_code:'FIXTURE_LF',
    operation_contract_code:'OVERALL-LF',event_code:'FIXTURE_EVENT'});
  assert.equal(first.state,'PRESENT');
  assert.equal(first.stage.step_id,'begin');
  assert.equal(first.stage.lifecycle_stage,'E1');
  assert.equal(first.event.contract_sha256,digest);
  assert.equal('event_id' in first.event,false);
  assert.equal(first.execution_id,null);
  const second = await resolveStage({request_ref:'request-saly',operation_code:'FIXTURE_SALY',
    operation_contract_code:'OVERALL-LF',event_code:'FIXTURE_EVENT'});
  assert.equal(second.stage.step_id,'start');
  assert.equal(second.event.state,'UNDETERMINED');
  assert.equal(second.domain,null);
  await db.query(`INSERT INTO private.lf_execution_pins_v1(execution_id,pin_kind,pin_sha256,pin_payload,stage)
    VALUES ('FIXTURE-HISTORY','OPERATION_REVISION',$1,'{}','E1'),
           ('FIXTURE-HISTORY','STEP_CONTRACT_SET',repeat('c',64),$2,'E1')`,
  [first.operation_revision_sha256,{steps:{begin:first.stage.contract_sha256}}]);
  const pinnedRequest = {mode:'PINNED',operation_code:'FIXTURE_LF',execution_id:'FIXTURE-HISTORY',step_id:'begin'};
  const pinned = await resolveStage(pinnedRequest);
  assert.equal(pinned.state,'PRESENT');
  assert.equal(pinned.pinned_step_contract_sha256,first.stage.contract_sha256);
  await db.exec(`UPDATE public.lf_operation_step_contracts SET purpose='changed' WHERE operation_code='FIXTURE_LF' AND step_id='begin'`);
  const drift = await resolveStage(pinnedRequest);
  assert.equal(drift.state,'UNDETERMINED');
  assert.equal(drift.stage,null);
  assert.equal(drift.pinned_step_contract_sha256,first.stage.contract_sha256);
  assert.equal((await resolveStage({...pinnedRequest,operation_code:'FIXTURE_SALY'})).code,'OPERATION_CONTEXT_UNATTESTED');
  const acl = await db.query(`SELECT has_function_privilege('service_role',
    'private.lf_operation_stage_contract_readback_v1(jsonb)','EXECUTE') AS exposed`);
  assert.equal(acl.rows[0].exposed,false);
  console.log(JSON.stringify({engine:engine.server_version,first,second,pinned,drift,model_calls:0,production_authority:false}));
} finally {
  await db.close();
}
