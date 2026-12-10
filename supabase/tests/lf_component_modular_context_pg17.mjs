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
const candidates = (await readdir(join(repo, 'supabase/migrations')))
  .filter((name) => /^\d{14}_lf_component_modular_context_readback_v1\.sql$/.test(name));
assert.equal(candidates.length, 1);
const migration = await readFile(url('supabase/migrations/' + candidates[0]), 'utf8');
const migrationCode = candidates[0].replace(/\.sql$/, '');

const repository = 'cristhianlujan/claude-persona-lf-patch';
const executionId = 'EXEC-SKILL-0123456789ABCDEF';
const revision = 'a'.repeat(64);
const interfaceSha = 'b'.repeat(64);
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
  interface: { interface_code: 'SANDBOX_ISOLATED_INSERT_V1', contract_sha256: interfaceSha },
};
const db = new PGlite();
try {
  const { rows: [server] } = await db.query('SHOW server_version');
  assert.match(server.server_version, /^17\./);
  // Transport-only fixture. The same installed qualification function and public RPC run below.
  // The private sources echo their authoritative arguments so neither can hide a scoping error.
  await db.exec(`
    CREATE ROLE anon; CREATE ROLE authenticated; CREATE ROLE service_role;
    CREATE SCHEMA private;
    CREATE TABLE public.lf_operation_execution (
      execution_id text PRIMARY KEY, operation_code text, target_type text, target_code text,
      target_repo text, target_path text, status text, manifest jsonb
    );
    CREATE TABLE public.fixture_qualification (revision text PRIMARY KEY);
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
          'identity',jsonb_build_object('state','PRESENT','code',k->>'code'))),'[]'::jsonb)
          FROM jsonb_array_elements($1->'keys') AS x(k)),
        'checks','[]'::jsonb,'comparisons','[]'::jsonb,'checkpoint',NULL)
    $$;
    CREATE FUNCTION private.lf_operation_stage_contract_readback_v1(jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $$
      SELECT jsonb_build_object('stage_state','PRESENT','event_contract_state','UNDETERMINED','event_ref',NULL,'query',$1)
    $$;
    CREATE FUNCTION private.lf_capability_interface_discovery_v1(jsonb) RETURNS jsonb LANGUAGE sql STABLE AS $$
      SELECT jsonb_build_object('state','UNDETERMINED','records','[]'::jsonb,'query',$1)
    $$;
    REVOKE ALL ON FUNCTION private.lf_operation_stage_contract_readback_v1(jsonb),
      private.lf_capability_interface_discovery_v1(jsonb) FROM PUBLIC;
  `);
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
  for (const mode of ['CURRENT', 'PINNED']) {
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
    assert.deepEqual(discovery.query, {
      ...modular.interface, schema_version: 'LF_CAPABILITY_INTERFACE_QUERY_V1', mode, execution_id: executionId,
    });
    assert.equal(stage.event_ref, null);
    assert.equal(discovery.state, 'UNDETERMINED');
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
