import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFile, readdir } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [repoPath, distribution] = process.argv.slice(2);
const repo = resolve(repoPath);
const url = (path) => pathToFileURL(join(repo, path));
const { PGlite } = await import(pathToFileURL(join(distribution, 'index.js')));
const { handleProfileContinuation, PROFILE_CREATOR_STEP_BATCH_ACTION } = await import(
  url('supabase/functions/lf-profiles-governance-caller-v1/profile_continuation.ts'));

const oldMigration = execFileSync('git', ['-C', repo, 'show',
  'HEAD:supabase/migrations/20261210032038_lf_harness_lifecycle_generic_readback_v1.sql'], { encoding: 'utf8' });
const oldBody = oldMigration.slice(oldMigration.indexOf('CREATE FUNCTION private.lf_lifecycle_creator_generic_qualified_v1('),
  oldMigration.lastIndexOf('COMMIT;'));
assert.ok(oldBody.includes('CREATE OR REPLACE FUNCTION public.lf_component_readback_v1('));
const discoverySource = execFileSync('git', ['-C', repo, 'show',
  'HEAD:supabase/migrations/20261210040801_lf_capability_interface_discovery_v1.sql'], { encoding: 'utf8' });
const candidates = (await readdir(join(repo, 'supabase/migrations')))
  .filter((name) => /^\d{14}_lf_component_modular_context_readback_v1\.sql$/.test(name));
assert.equal(candidates.length, 1);
const migration = await readFile(url('supabase/migrations/' + candidates[0]), 'utf8');
const migrationCode = candidates[0].replace(/\.sql$/, '');

const repository = 'cristhianlujan/claude-persona-lf-patch';
const executionId = 'EXEC-SKILL-0123456789ABCDEF';
const revision = 'a'.repeat(64);
// #5680 advertises this read-only interface for the Creator's operation scope.
const descriptorSha = 'd74b6e9ce08cd4dc44dd874f527a5c510a1b158aa788c3ba6c9790ade027f75a';
const insertSha = '115f320f0b6770623ff798f4d1c88c93b15e13af97777f885ef6f648f79b25b8';
const capabilityRevision = 'c'.repeat(64);
const identity = {
  method: 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1',
  repository,
  workflow_ref: repository + '/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main',
  run_id: '12001',
  workflow_sha: 'a'.repeat(40),
};
const child = {
  execution_id: executionId, operation_code: 'CREACION_PERFIL_LF', target_type: 'PERFIL',
  target_repo: repository, target_code: 'PERFIL-FIXTURE-LF', target_path: 'profiles/fixture_lf',
  status: 'IN_PROGRESS',
  manifest: {
    governed_caller_method: 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CREATE_V1',
    caller_repository: repository, caller_workflow_ref: identity.workflow_ref,
    production_authorized: false, runtime_enabled: false, promotion_authorized: false, github_write_executed: false,
  },
};
const modular = {
  stage: { step_id: 'init_execution', operation_contract_code: 'CONTRACT-FIXTURE', event_code: 'FIXTURE_STARTED' },
  interface: { interface_code: 'SANDBOX_OPERATION_DESCRIPTOR_V1', contract_sha256: descriptorSha },
};
const db = new PGlite();
try {
  const { rows: [server] } = await db.query('SHOW server_version');
  assert.match(server.server_version, /^17\./);
  // Transport-only fixture. The same installed qualification function and public RPC run below.
  // Discovery uses the exact published reader. Stage and projection fixtures isolate the transport.
  await db.exec(`
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role; CREATE ROLE supabase_read_only_user;
    CREATE SCHEMA private;
    CREATE TABLE public.lf_operation_execution (
      execution_id text PRIMARY KEY, operation_code text, target_type text, target_code text,
      target_repo text, target_path text, status text, manifest jsonb
    );
    CREATE TABLE public.fixture_qualification (revision text PRIMARY KEY);
    CREATE TABLE public.lf_capability_registry (capability_code text PRIMARY KEY,status text);
    CREATE TABLE public.lf_capability_version_registry
      (capability_code text,version text,manifest_sha256 text,release_state text,manifest jsonb);
    CREATE TABLE public.lf_capability_current (capability_code text,version text,manifest_sha256 text);
    CREATE TABLE public.lf_capability_binding
      (execution_id text,capability_code text,bound_version text,bound_manifest_sha256 text,binding_state text);
    CREATE TYPE private.fixture_pin AS (pin_sha256 text);
    CREATE FUNCTION private.lf_execution_pin_current_v1(text,text) RETURNS private.fixture_pin
      LANGUAGE sql STABLE AS $$ SELECT ROW(repeat('a',64))::private.fixture_pin $$;
    CREATE FUNCTION public.lf_execution_continuation_decide_v1(text) RETURNS jsonb
      LANGUAGE sql STABLE AS $$ SELECT '{"decision":"SAME_EXECUTION"}'::jsonb $$;
    CREATE FUNCTION public.lf_router_downstream_authority_validate_v1(text) RETURNS jsonb
      LANGUAGE sql STABLE AS $$ SELECT '{"code":"ROUTER_DOWNSTREAM_AUTHORITY_VALID"}'::jsonb $$;
    CREATE FUNCTION public.lf_qualification_current_v1(text,text,text) RETURNS boolean
      LANGUAGE sql STABLE AS $$ SELECT EXISTS (SELECT FROM public.fixture_qualification WHERE revision=$3) $$;
    CREATE FUNCTION public.lf_profile_continuity_qualification_read_v1(text,text) RETURNS boolean
      LANGUAGE sql STABLE AS $$ SELECT true $$;
    CREATE FUNCTION private.lf_component_readback_projection_v1(jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $$
      SELECT jsonb_build_object('schema_version','LF_COMPONENT_READBACK_V1','mode',$1->>'mode',
        'components',(SELECT coalesce(jsonb_agg(jsonb_build_object('key',k - 'detail',
          'identity',jsonb_build_object('state','PRESENT','code',k->>'code'),
          'revision',jsonb_build_object('version',v.version,'manifest_sha256',v.manifest_sha256))),'[]'::jsonb)
          FROM jsonb_array_elements($1->'keys') AS x(k)
          LEFT JOIN public.lf_capability_version_registry v ON v.capability_code=k->>'code'),
        'checks','[]'::jsonb,'comparisons','[]'::jsonb,'checkpoint',NULL)
    $$;
    CREATE FUNCTION private.lf_operation_stage_contract_readback_v1(jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $$
      SELECT jsonb_build_object('stage_state','PRESENT','event_contract_state','UNDETERMINED','event_ref',NULL,'query',$1)
    $$;
    REVOKE ALL ON FUNCTION private.lf_operation_stage_contract_readback_v1(jsonb) FROM PUBLIC;
  `);
  await db.exec(discoverySource);
  await db.exec(oldBody);
  await assert.rejects(db.exec(migration), /TRAIN_AUTHORITY_REQUIRED/);
  await db.exec('ROLLBACK');
  await db.query(`INSERT INTO public.lf_operation_execution VALUES (
    'EXEC-DB-TRAIN-PR1-'||left($1,14)||'-R9','ACTUALIZACION_DB_LF','MIGRATION',$1,$2,
    'supabase/migrations/'||$1||'.sql','IN_PROGRESS','{"producer":"lf-migration-merge-train","pr":"1","train_run_id":"9"}')`,
  [migrationCode, repository]);
  await db.exec(migration);
  await db.query(`INSERT INTO public.lf_operation_execution
    (execution_id,operation_code,target_type,target_repo,target_code,target_path,status,manifest)
    VALUES ($1,$2,$3,$4,$5,$6,$7,$8)`,
    [executionId, child.operation_code, child.target_type, repository, child.target_code, child.target_path,
      child.status, child.manifest]);
  const query = {
    mode: 'CURRENT', keys: [], checks: [], comparisons: [], include: [], page: { size: 20, after: [] },
    modular_context: modular,
  };
  async function read(caller, request) {
    const { rows: [{ result }] } = await db.query(
      'SELECT public.lf_component_readback_v1($1,$2::jsonb,$3::jsonb) result', [executionId, caller, request]);
    return result;
  }
  const unqualified = await read(identity, query);
  assert.equal(unqualified.outcome, 'COMPONENT_READBACK_PROOF', JSON.stringify(unqualified));
  await db.query('INSERT INTO public.fixture_qualification VALUES ($1)', [revision]);
  await db.exec('BEGIN READ ONLY; SET LOCAL ROLE service_role');

  const calls = [];
  const fetchFn = async (address, request) => {
    const path = new URL(address);
    calls.push([request.method, path.pathname]);
    assert.equal(request.headers.authorization, 'Bearer fixture-role');
    if (path.pathname === '/rest/v1/lf_operation_execution') {
      assert.equal(path.searchParams.get('execution_id'), 'eq.' + executionId);
      return Response.json([child]);
    }
    assert.equal(path.pathname, '/rest/v1/rpc/lf_component_readback_v1');
    const payload = JSON.parse(request.body);
    assert.equal(payload.p_authority_execution_id, executionId);
    return Response.json(await read(payload.p_caller, payload.p_query));
  };
  const config = { supabaseUrl: 'https://readback-fixture.invalid', serviceRoleKey: 'fixture-role', repository };
  async function transport(mode) {
    calls.length = 0;
    const reply = await handleProfileContinuation(PROFILE_CREATOR_STEP_BATCH_ACTION, {
      execution_id: executionId,
      component_readback: {
        schema_version: 'LF_COMPONENT_READBACK_V1', authority_execution_id: executionId,
        query: { mode, ...(mode === 'PINNED' ? { execution_id: executionId } : {}),
          components: [{ type: 'OPERATION', code: 'CREACION_PERFIL_LF' }] },
        modular_context: modular,
      },
    }, config, fetchFn, identity.workflow_sha, identity);
    const out = await reply.json();
    assert.equal(reply.status, 200, JSON.stringify(out));
    assert.equal(out.write_executed, false);
    assert.equal(out.lifecycle.admitted_now, false);
    assert.equal(out.transport.additional_model_calls, 0);
    assert.equal(out.transport.database_queries, 2);
    assert.equal(out.component_readback.components[0].identity.code, child.operation_code);
    assert.deepEqual(calls, [
      ['GET', '/rest/v1/lf_operation_execution'], ['POST', '/rest/v1/rpc/lf_component_readback_v1'],
    ]);
    const { stage, discovery } = out.modular_context;
    assert.deepEqual(stage.query, {
      ...modular.stage, schema_version: 'LF_OPERATION_STAGE_QUERY_V1',
      mode, execution_id: executionId, operation_code: child.operation_code,
    });
    assert.deepEqual(discovery.context, {
      mode, execution_id: executionId, consumer_scope: 'OPERATION/CREACION_PERFIL_LF',
    });
    assert.equal(stage.event_ref, null);
    return discovery;
  }
  for (const mode of ['CURRENT', 'PINNED']) {
    assert.equal((await transport(mode)).state, 'UNDETERMINED');
  }
  assert.equal((await read(identity, { ...query, modular_context: {
    stage: { ...modular.stage, operation_code: 'SALY' },
  } })).code, 'READBACK_QUERY_INVALID');
  assert.equal((await read(identity, { ...query, modular_context: {
    interface: { ...modular.interface, consumer_scope: 'OPERATION/OTHER' },
  } })).code, 'READBACK_QUERY_INVALID');
  assert.equal((await read(identity, { ...query, modular_context: {
    stage: { step_id: 'init_execution', event_code: 'UNBOUND' },
  } })).code, 'READBACK_QUERY_INVALID');
  assert.equal((await read({ ...identity, workflow_ref: 'incorrect' }, query)).code, 'READBACK_SCOPE_REQUIRED');
  await db.exec('ROLLBACK');
  await db.exec("INSERT INTO public.lf_capability_registry VALUES ('SANDBOX_CONSTRUCTION','ACTIVE')");
  await db.query(`INSERT INTO public.lf_capability_version_registry VALUES
    ('SANDBOX_CONSTRUCTION','2.0.0-fixture',$1,'RELEASED',$2::jsonb)`, [capabilityRevision, {
    compatibility: { provided_interfaces: [
      { ...modular.interface, consumer_scopes: ['OPERATION/CREACION_PERFIL_LF'] },
      { interface_code: 'SANDBOX_ISOLATED_INSERT_V1', contract_sha256: insertSha,
        consumer_scopes: ['OPERATION/ANALISIS_RIESGO_CONTENIDO_LF','OPERATION/INGESTA_EMPRESARIAL_SALY'] },
    ] },
  }]);
  await db.query(`INSERT INTO public.lf_capability_current VALUES ('SANDBOX_CONSTRUCTION','2.0.0-fixture',$1)`,
    [capabilityRevision]);
  const selected = await transport('CURRENT');
  assert.equal(selected.state, 'PRESENT');
  assert.equal(selected.records[0].manifest_sha256, capabilityRevision);
  assert.equal((await transport('PINNED')).state, 'UNDETERMINED');
  await db.query(`INSERT INTO public.lf_capability_binding VALUES
    ($1,'SANDBOX_CONSTRUCTION','2.0.0-fixture',$2,'PINNED')`, [executionId, capabilityRevision]);
  const pinned = await transport('PINNED');
  assert.equal(pinned.state, 'PRESENT');
  assert.equal(pinned.records[0].manifest_sha256, capabilityRevision);
  const insert = await read(identity, { ...query, modular_context: { interface: {
    interface_code: 'SANDBOX_ISOLATED_INSERT_V1', contract_sha256: insertSha,
  } } });
  assert.equal(insert.modular_context.discovery.state, 'UNDETERMINED');
  await db.query(`UPDATE public.lf_operation_execution SET manifest=manifest||jsonb_build_object(
    'creator_continuity_binding',jsonb_build_object('caller_method',$1::text,'workflow_ref',$2::text,
      'scope','PREWRITE_EVIDENCE_ONLY','operation_revision_sha256',$3::text)) WHERE execution_id=$4`,
  [identity.method, identity.workflow_ref, revision, executionId]);
  assert.equal((await read(identity, query)).code, 'READBACK_SCOPE_REQUIRED');
  const { modular_context, ...legacyQuery } = query;
  const old = await read(identity, legacyQuery);
  assert.equal(old.outcome, 'COMPONENT_READBACK_READY');
  assert.equal('modular_context' in old, false);
  console.log('LF_COMPONENT_MODULAR_CONTEXT_PG17_PASS');
} catch (error) {
  console.error(error.message, error.detail ?? '', error.position ?? '');
  process.exitCode = 1;
} finally {
  await db.close();
}
