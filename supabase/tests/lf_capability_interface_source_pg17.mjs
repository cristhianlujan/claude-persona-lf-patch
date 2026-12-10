import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFile } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [repoPath, distribution] = process.argv.slice(2);
const repo = resolve(repoPath);
const { PGlite } = await import(pathToFileURL(join(distribution, 'index.js')));
const { pgcrypto } = await import(pathToFileURL(join(distribution, 'contrib', 'pgcrypto.js')));
const git = (args) => execFileSync('git', ['-C', repo, ...args], {encoding:'utf8'});
const migration = (suffix) => {
  const names = git(['ls-tree', '--name-only', 'HEAD:supabase/migrations']).split(/\r?\n/);
  const candidates = names.filter((name) => name.endsWith('_' + suffix + '.sql'));
  assert.equal(candidates.length, 1, suffix);
  return git(['show', 'HEAD:supabase/migrations/' + candidates[0]]);
};
const db = new PGlite({extensions:{pgcrypto}});
const fixturePath = join(repo, 'supabase/tests/fixtures');
const scope = 'OPERATION/CREACION_PERFIL_LF';
const iface = {interface_code:'lf-test/sandbox-effects/v1',contract_sha256:'a'.repeat(64)};
const query = {schema_version:'LF_CAPABILITY_INTERFACE_QUERY_V1',mode:'CURRENT',execution_id:'FIXTURE-OLD',...iface};

try {
  const {rows: [engine]} = await db.query('SHOW server_version');
  assert.match(engine.server_version, /^17\./);
  const fixture = JSON.parse(await readFile(join(fixturePath, 'lf_evaluator_creator_fixture_v1.json'), 'utf8'));
  await db.exec(fixture.setup);
  await db.exec('CREATE SCHEMA private; CREATE ROLE supabase_read_only_user;');
  await db.exec(await readFile(join(fixturePath, 'lf_component_readback_transport_fixture_v1.sql'), 'utf8'));
  await db.exec(`CREATE FUNCTION public.lf_creator_pinned_revision_read_v1(text) RETURNS text LANGUAGE sql STABLE AS $$
      SELECT public.lf_creator_pinned_context_v1($1)->>'revision_sha256' $$`);
  const projection = migration('lf_component_capability_projection_v1');
  for (const name of ['lf_component_manifest_dependency_refs_v1','lf_component_readback_projection_v1']) {
    const ddl = projection.match(new RegExp(`CREATE OR REPLACE FUNCTION private\\.${name}\\b[\\s\\S]*?\\bAS\\s+(\\$\\w+\\$)[\\s\\S]*?\\1;`, 'i'));
    assert.ok(ddl, name);
    await db.exec(ddl[0]);
  }
  await db.exec(migration('lf_capability_interface_discovery_v1'));
  await db.query(`UPDATE public.lf_capability_version_registry
    SET manifest=manifest||jsonb_build_object('compatibility', $1::jsonb)
    WHERE capability_code='CAP_FIXTURE'`,
  [{provided_interfaces:[{...iface,consumer_scopes:[scope]}]}]);
  await db.exec('COMMIT');

  const discover = async (payload) => (await db.query(
    'SELECT private.lf_capability_interface_discovery_v1($1) AS value',[payload]
  )).rows[0].value;
  const current = await discover(query);
  assert.equal(current.state,'PRESENT',JSON.stringify(current));
  assert.equal(current.context.consumer_scope,scope);
  assert.equal(current.records[0].version,'2.0.0');
  assert.equal(current.records[0].readback.activation.source,'lf_capability_current');
  assert.equal(current.records[0].readback.revision.manifest_sha256,'2'.repeat(64));
  assert.equal(JSON.stringify(current).includes('DO_NOT_TRANSPORT'),false);
  const pinned = await discover({...query,mode:'PINNED'});
  assert.equal(pinned.state,'PRESENT');
  assert.equal(pinned.records[0].version,'1.0.0');
  assert.equal(pinned.records[0].release_state,'RELEASED');
  assert.equal(pinned.records[0].readback.activation.source,'lf_capability_binding');
  await db.exec(`UPDATE public.lf_capability_version_registry SET release_state='RETIRED'
    WHERE capability_code='CAP_FIXTURE' AND version='1.0.0'`);
  const history = await discover({...query,mode:'PINNED'});
  assert.equal(history.state,'HISTORICAL_ONLY');
  assert.deepEqual(history.records,[]);
  assert.equal(history.historical_references[0].version,'1.0.0');
  assert.equal(history.historical_references[0].manifest_sha256,'1'.repeat(64));
  assert.equal((await discover({...query,mode:'PINNED',execution_id:'FIXTURE-UNPINNED'})).state,'UNDETERMINED');
  assert.equal((await discover({...query,contract_sha256:'b'.repeat(64)})).state,'UNDETERMINED');

  await db.exec(`INSERT INTO public.lf_capability_registry VALUES ('CAP_NEW_OFFER','ACTIVE'),('CAP_OTHER_SCOPE','ACTIVE');
    INSERT INTO public.lf_capability_version_registry
    SELECT code,'1.0.0',repeat(digest,64),'RELEASED','src','docs','validator',
      jsonb_build_object('compatibility',jsonb_build_object('provided_interfaces',jsonb_build_array(
        jsonb_build_object('interface_code','lf-test/sandbox-effects/v1',
          'contract_sha256',repeat('a',64),'consumer_scopes',jsonb_build_array(scope)))))
    FROM (VALUES ('CAP_NEW_OFFER','4','OPERATION/CREACION_PERFIL_LF'),
                 ('CAP_OTHER_SCOPE','5','OPERATION/INGESTA_EMPRESARIAL_SALY')) t(code,digest,scope);
    INSERT INTO public.lf_capability_current VALUES
      ('CAP_NEW_OFFER','1.0.0',repeat('4',64)),('CAP_OTHER_SCOPE','1.0.0',repeat('5',64))`);
  const next = await discover(query);
  assert.deepEqual(next.records.map(({capability_code})=>capability_code),['CAP_FIXTURE','CAP_NEW_OFFER']);
  assert.equal((await discover({...query,execution_id:'MISSING-EXECUTION'})).code,'DISCOVERY_CONTEXT_UNATTESTED');
  const acl = await db.query(`SELECT has_function_privilege('service_role',
    'private.lf_capability_interface_discovery_v1(jsonb)','EXECUTE') AS exposed`);
  assert.equal(acl.rows[0].exposed,false);
  console.log(JSON.stringify({engine:engine.server_version,current:next,pinned,history,model_calls:0,production_authority:false}));
} finally {
  await db.close();
}
