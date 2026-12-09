import assert from 'node:assert/strict';
import { generateKeyPairSync, sign, verify } from 'node:crypto';
import { readdir, readFile } from 'node:fs/promises';
import { createServer } from 'node:http';
import { stripTypeScriptTypes } from 'node:module';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { runInNewContext } from 'node:vm';

const [candidate, pgliteDirectory] = process.argv.slice(2);
const dist = pathToFileURL(resolve(pgliteDirectory) + '/');
const { PGlite } = await import(new URL('index.js', dist));
const { pgcrypto } = await import(new URL('contrib/pgcrypto.js', dist));
const localFixtures = new URL('./fixtures/', import.meta.url);
const migrationDir = join(candidate, 'supabase/migrations');
const migrationNames = (await readdir(migrationDir)).filter((name) => /^\d{14}_lf_component_readback_v1\.sql$/.test(name));
assert.equal(migrationNames.length, 1, 'exactly one readback migration');
const migration = join('supabase/migrations', migrationNames[0]);
const runtimeDirectory = join(candidate, 'supabase/functions/run-creacion-perfil-lf');
const gatewayDirectory = join(candidate, 'supabase/functions/lf-profile-creator-governance-caller-v1');
const { readProfileComponents } = await import(pathToFileURL(join(runtimeDirectory, 'component_readback.mjs')));
const repo = 'cristhianlujan/claude-persona-lf-patch';
const method = 'GITHUB_ACTIONS_OIDC_EXACT_PROFILE_UPDATE_V1';
const workflow = `${repo}/.github/workflows/lf-customer-profile-creator-governance-caller.yml@refs/heads/main`;
const audience = 'lf-profile-creator-governance-caller-v1';
const fixtureSecret = 'local-service-role-fixture';
const authority = 'FIXTURE-OLD';
const judge = { type: 'EVALUATOR', code: 'CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1' };
const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
const encode = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
const bytes = (value) => Buffer.byteLength(JSON.stringify(value));
const db = new PGlite({ extensions: { pgcrypto } });
const counts = { gateway: 0, runtime: 0, database: 0, legacyReads: 0, unexpected: 0 };
const claims = {
  iss: 'https://token.actions.githubusercontent.com', aud: audience, repository: repo,
  repository_id: '1244397752', workflow: 'LF Customer Profile Creator Governance Caller',
  ref: 'refs/heads/main', workflow_ref: workflow, event_name: 'workflow_dispatch',
  run_id: '10001', workflow_sha: 'a'.repeat(40), exp: Math.floor(Date.now() / 1000) + 600,
};

function signedToken(overrides = {}) {
  const unsigned = `${encode({ alg: 'RS256', kid: 'local-test' })}.${encode({ ...claims, ...overrides })}`;
  return `${unsigned}.${sign('RSA-SHA256', Buffer.from(unsigned), privateKey).toString('base64url')}`;
}

async function fixtureJwtVerify(token, _keyset, options) {
  const [header, payload, signature] = token.split('.');
  const protectedHeader = JSON.parse(Buffer.from(header, 'base64url'));
  const decoded = JSON.parse(Buffer.from(payload, 'base64url'));
  assert.ok(options.algorithms.includes(protectedHeader.alg));
  assert.ok(verify('RSA-SHA256', Buffer.from(`${header}.${payload}`), publicKey, Buffer.from(signature, 'base64url')));
  assert.equal(decoded.iss, options.issuer);
  assert.equal(decoded.aud, options.audience);
  assert.ok(decoded.exp > Date.now() / 1000);
  return { payload: decoded };
}

async function loadEdge(directory, globals, url) {
  const typescript = await readFile(join(directory, 'index.ts'), 'utf8');
  // Keep the actual handlers and their caller checks. This local fixture
  // supplies JWKS/clock-independent credentials and hooks unused imports.
  const code = typescript.replace(/^import .*;\r?$/gm, '');
  let handler;
  runInNewContext(stripTypeScriptTypes(code, { mode: 'transform' }), {
    Request, Response, Headers, TextEncoder, URL, AbortSignal, performance, crypto, fetch, console,
    Deno: {
      env: { get: (key) => ({ SUPABASE_URL: url, SUPABASE_SERVICE_ROLE_KEY: fixtureSecret })[key] },
      serve: (callback) => { handler = callback; },
    },
    ...globals,
  });
  assert.equal(typeof handler, 'function');
  return handler;
}

let gateway;
let runtime;
let lastRpc;
const server = createServer(async (incoming, outgoing) => {
  try {
    const chunks = [];
    for await (const chunk of incoming) chunks.push(chunk);
    const request = new Request(`${baseUrl}${incoming.url}`, {
      method: incoming.method, headers: incoming.headers,
      body: chunks.length ? Buffer.concat(chunks) : undefined,
    });
    let result;
    switch (new URL(request.url).pathname) {
      case '/functions/v1/lf-profile-creator-governance-caller-v1':
        counts.gateway++;
        result = await gateway(request);
        break;
      case '/functions/v1/run-creacion-perfil-lf':
        counts.runtime++;
        result = await runtime(request);
        break;
      case '/rest/v1/rpc/lf_component_readback_v1': {
        counts.database++;
        assert.equal(request.headers.get('authorization'), `Bearer ${fixtureSecret}`);
        lastRpc = await request.json();
        const { p_authority_execution_id, p_caller, p_query } = lastRpc;
        const { rows: [row] } = await db.query(
          'SELECT public.lf_component_readback_v1($1,$2::jsonb,$3::jsonb) result',
          [p_authority_execution_id, p_caller, p_query],
        );
        result = Response.json(row.result);
        break;
      }
      case '/rest/v1/lf_operation_execution':
        counts.legacyReads++;
        result = Response.json([]);
        break;
      default:
        counts.unexpected++;
        result = Response.json({ error: 'unexpected fixture request' }, { status: 404 });
    }
    outgoing.writeHead(result.status, Object.fromEntries(result.headers));
    outgoing.end(Buffer.from(await result.arrayBuffer()));
  } catch (error) {
    outgoing.writeHead(500);
    outgoing.end(error.message);
  }
});

async function call(query, { id = authority, token = signedToken(), body = {} } = {}) {
  const payload = {
    action: 'profile_operation_next_step_v1', execution_id: id, ...body,
    ...(query && { component_readback: { schema_version: 'LF_COMPONENT_READBACK_V1', authority_execution_id: id, query } }),
  };
  const t0 = performance.now();
  const response = await fetch(`${baseUrl}/functions/v1/lf-profile-creator-governance-caller-v1`, {
    method: 'POST', headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
    body: JSON.stringify(payload),
  });
  const result = await response.json();
  return { status: response.status, elapsed_ms: performance.now() - t0, request_bytes: bytes(payload), response_bytes: bytes(result), result };
}

await new Promise((resolveListen, reject) => {
  server.once('error', reject);
  server.listen(0, '127.0.0.1', resolveListen);
});
const baseUrl = `http://127.0.0.1:${server.address().port}`;
try {
  const { rows: [engine] } = await db.query('SHOW server_version');
  assert.match(engine.server_version, /^17\./);
  const prior = JSON.parse(await readFile(new URL('lf_evaluator_creator_fixture_v1.json', localFixtures), 'utf8'));
  await db.exec(prior.setup);
  await db.exec('CREATE SCHEMA private; CREATE ROLE supabase_read_only_user;');
  await db.exec(await readFile(new URL('lf_component_readback_transport_fixture_v1.sql', localFixtures), 'utf8'));
  await db.query(`UPDATE public.lf_operation_execution
    SET target_type='PERFIL',target_repo=$1,
      manifest=jsonb_build_object('caller_repository',$1::text,'governed_caller_method',$2::text,'caller_workflow_ref',$3::text)
    WHERE execution_id IN ('FIXTURE-OLD','FIXTURE-UNPINNED')`, [repo, method, workflow]);
  await db.exec(`INSERT INTO public.lf_creator_execution_revision_pin_v1(execution_id,revision_sha256,fixture_context)
    VALUES ('FIXTURE-UNPINNED',repeat('f',64),NULL)`);
  await db.exec(await readFile(join(candidate, migration), 'utf8'));
  await db.exec('COMMIT');
  const { rows: [acl] } = await db.query(`SELECT
    has_function_privilege('service_role','public.lf_component_readback_v1(text,jsonb,jsonb)','EXECUTE') AS bridge,
    has_function_privilege('anon','public.lf_component_readback_v1(text,jsonb,jsonb)','EXECUTE') AS anon,
    has_function_privilege('authenticated','public.lf_component_readback_v1(text,jsonb,jsonb)','EXECUTE') AS authenticated,
    has_function_privilege('supabase_read_only_user','public.lf_component_readback_v1(text,jsonb,jsonb)','EXECUTE') AS ro,
    has_function_privilege('service_role','private.lf_component_readback_projection_v1(jsonb)','EXECUTE') AS private`);
  assert.deepEqual(acl, { bridge: true, anon: false, authenticated: false, ro: false, private: false });
  await db.exec('BEGIN READ ONLY; SET LOCAL ROLE service_role');
  gateway = await loadEdge(gatewayDirectory, {
    // Signed fixture tokens exercise the unchanged repository/ref/event gate.
    createRemoteJWKSet: () => publicKey, jwtVerify: fixtureJwtVerify,
  }, baseUrl);
  runtime = await loadEdge(runtimeDirectory, { readProfileComponents }, baseUrl);

  const current = {
    mode: 'CURRENT', components: [judge], include: ['EVIDENCE','DEPENDENCIES'],
    dependency_checks: [{ from: judge, relation: 'CONSUMED_BY', to: { type: 'OPERATION_STEP', code: 'CREACION_PERFIL_LF/j18' } }],
  };
  const pinned = {
    mode: 'PINNED', execution_id: authority, components: [judge], page: { size: 1 },
    include: ['PINNED_REVISION','EVIDENCE','DEPENDENCIES','CHECKPOINT'],
  };
  const unknown = { ...pinned, execution_id: 'FIXTURE-UNPINNED' };
  const ready = ({ status, result }) => {
    assert.equal(status, 200, JSON.stringify(result));
    assert.equal(result.outcome, 'COMPONENT_READBACK_READY');
    assert.equal(result.transport.runtime_requests, 1);
    assert.equal(result.result.transport.database_queries, 1);
    assert.equal(result.result.transport.additional_model_calls, 0);
    assert.equal(result.result.write_executed, false);
    return result.result.component_readback;
  };
  const now = ready(await call(current, { body: { caller: { method: 'forged' } } }));
  assert.equal(lastRpc.p_caller.method, method);
  assert.equal(now.components[0].evidence.effective_judge.judge_sha, 'b'.repeat(64));
  assert.equal(now.dependency_checks[0].state, 'PRESENT');
  const history = ready(await call(pinned));
  assert.equal(history.components[0].revision.sha256, 'a'.repeat(64));
  assert.equal(history.pinned_revision.state, 'PRESENT');
  assert.equal(history.checkpoint.seq, '3');
  const more = ready(await call({ ...pinned, page: { size: 1, after: [
    { section: 'EFFECTS', cursor: history.checkpoint.next_cursor },
  ] } }));
  assert.equal(more.checkpoint.seq, history.checkpoint.seq);
  assert.notEqual(more.checkpoint.effects[0].scope, history.checkpoint.effects[0].scope);
  const indeterminate = ready(await call(unknown, { id: 'FIXTURE-UNPINNED' }));
  assert.equal(indeterminate.pinned_revision.state, 'UNDETERMINED');
  assert.equal(indeterminate.components[0].revision.state, 'UNDETERMINED');

  const beforeDenied = { ...counts };
  for (const token of [signedToken({ aud: 'wrong-audience' }), signedToken({ ref: 'refs/heads/codex/draft' }),
    signedToken({ event_name: 'pull_request' }), 'invalid-signature']) {
    assert.equal((await call(current, { token })).status, 401);
  }
  const cross = await call({ ...pinned, execution_id: 'FIXTURE-UNPINNED' });
  assert.equal(cross.status, 409);
  assert.equal(cross.result.result.code, 'READBACK_SCOPE_REQUIRED');
  assert.equal(counts.runtime - beforeDenied.runtime, 1);
  assert.equal(counts.database - beforeDenied.database, 0);
  const denied = await call(current, { id: 'FIXTURE-LEGACY' });
  assert.equal(denied.result.result.code, 'READBACK_SCOPE_REQUIRED');
  assert.equal(counts.database - beforeDenied.database, 1);
  assert.equal(counts.legacyReads, 0);
  assert.equal((await call(null)).status, 409);
  assert.equal(counts.legacyReads, 1);
  assert.equal(counts.unexpected, 0);

  const measurements = {};
  for (const [label, query, id] of [['CURRENT',current,authority], ['PINNED',pinned,authority], ['UNDETERMINED',unknown,'FIXTURE-UNPINNED']]) {
    const samples = [];
    const before = counts.database;
    for (let i = 0;i < 20;i++) {
      const measured = await call(query, { id });
      ready(measured);
      samples.push(measured);
    }
    const ms = samples.map((sample) => sample.elapsed_ms).sort((a,b) => a-b);
    measurements[label] = {
      n: samples.length, p50_ms: +ms[9].toFixed(2), p95_ms: +ms[18].toFixed(2),
      request_bytes: samples[0].request_bytes, response_bytes: samples[0].response_bytes,
      context_bytes: samples[0].result.result.transport.context_bytes,
      db_queries_per_request: (counts.database-before)/samples.length, additional_model_calls: 0,
    };
  }
  console.log(JSON.stringify({ pg:engine.server_version, workload:'SIGNED_OIDC_FIXTURE', measurements }, null, 2));
} finally {
  await new Promise((resolveClose) => server.close(resolveClose));
  await db.close();
}
