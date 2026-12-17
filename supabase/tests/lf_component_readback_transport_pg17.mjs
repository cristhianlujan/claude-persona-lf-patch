import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { readFile, readdir } from 'node:fs/promises';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const [repoPath, distribution] = process.argv.slice(2);
const repo = resolve(repoPath);
const url = (path) => pathToFileURL(join(repo, path));
const { PGlite } = await import(pathToFileURL(join(distribution, 'index.js')));
const { pgcrypto } = await import(pathToFileURL(join(distribution, 'contrib', 'pgcrypto.js')));
const { handleProfileContinuation, PROFILE_CREATOR_STEP_BATCH_ACTION } = await import(
  url('supabase/functions/lf-profiles-governance-caller-v1/profile_continuation.ts'));
const fixturePath = 'supabase/tests/fixtures/';
const creatorFixture = JSON.parse(await readFile(url(fixturePath + 'lf_evaluator_creator_fixture_v1.json'), 'utf8'));
const readbackMigrationNames = (await readdir(join(repo, 'supabase/migrations'))).filter(
  (name) => /^\d{14}_lf_component_readback_v1\.sql$/.test(name));
assert.equal(readbackMigrationNames.length, 1);
const migrationSource = (name) => execFileSync('git', ['-C', repo, 'show', 'HEAD:supabase/migrations/' + name], { encoding: 'utf8' });
const continuity = migrationSource('20261208122030_lf_profile_creation_phase4_judges_v1.sql');
const continuationMigration = migrationSource('20261209102500_lf_open_successor_execution_v1.sql');
const qualificationPreimage = continuity.match(
  /CREATE OR REPLACE FUNCTION public\.lf_profile_continuity_qualification_read_v1\b[\s\S]*?\bAS\s+(\$[A-Za-z_]*\$)[\s\S]*?\1;/i);
const qualificationPatch = continuationMigration.match(
  /after_def:=replace\(after_def,\$old\$( SELECT \* INTO a FROM public\.lf_operation_execution WHERE execution_id=b->>'bound_by_execution_id';)\$old\$,\$new\$([\s\S]*?)\$new\$\);/);
assert.ok(qualificationPreimage && qualificationPatch, 'read the canonical continuity qualification and successor overlay');
assert.equal(qualificationPreimage[0].split(qualificationPatch[1]).length, 2);
const actualQualification = qualificationPreimage[0].replace(qualificationPatch[1], () => qualificationPatch[2]);

const repository = 'cristhianlujan/claude-persona-lf-patch';
const identity = {
  method: 'GITHUB_ACTIONS_OIDC_GOVERNED_NATIVE_PROFILE_CONTINUATION_V1',
  repository,
  workflow_ref: `${repository}/.github/workflows/lf-edge-deploy-credential-readback.yml@refs/heads/main`,
  run_id: '12001',
  workflow_sha: 'a'.repeat(40),
};
const executionId = 'EXEC-NATIVE-CREATOR-FIXTURE-005';
const predecessor = 'EXEC-NATIVE-CREATOR-FIXTURE-004';
const actorId = 'EXEC-PROFILE-GATE2-AAAAAAAAAAAAAAAAAAAAAAAA';
const skillRun = 'RUN-ABCDEF1234567890';
const revision = 'f'.repeat(64);
const tree = 'a'.repeat(40);
const ledger = 'b'.repeat(64);
const flags = { production_authorized: false, runtime_enabled: false, promotion_authorized: false, github_write_executed: false };
const child = {
  execution_id: executionId, operation_code: 'CREACION_PERFIL_LF', target_code: 'PERFIL-PROCESS-ARCHITECT-LF',
  target_type: 'PERFIL', target_path: 'profiles/process_architect_lf', target_repo: repository,
  status: 'IN_PROGRESS', created_by_execution_id: actorId,
  manifest: {
    ...flags, documentary_preflight: { candidate_source_tree_sha: tree }, supersedes_execution: predecessor,
    predecessor_ledger_sha256: ledger, historical_step_approvals_transfer: false,
    profile_handoff: { source_execution_id: actorId, skill_run_id: skillRun },
    creator_continuity_binding: {
      schema_version: 'LF_CREATOR_CONTINUITY_BINDING_V1', source_kind: 'GOVERNED_SUCCESSOR_SKILL',
      execution_id: executionId, operation_code: 'CREACION_PERFIL_LF', target_code: 'PERFIL-PROCESS-ARCHITECT-LF',
      target_path: 'profiles/process_architect_lf', repository, historical_parent_execution_id: actorId,
      bound_by_execution_id: actorId, caller_method: identity.method, workflow_ref: identity.workflow_ref,
      scope: 'PREWRITE_EVIDENCE_ONLY', production_authorized: false, promotion_authorized: false,
      github_write_allowed: false, candidate_tree: tree, operation_revision_sha256: revision,
      predecessor_execution_id: predecessor, historical_step_approvals_transfer: false,
      predecessor_ledger_sha256: ledger, skill_run_id: skillRun,
    },
  },
};
const actor = {
  execution_id: actorId, operation_code: 'EJECUCION_PERFIL_LF', target_type: 'PERFIL',
  target_code: 'PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF', status: 'IN_PROGRESS',
  manifest: {
    read_only: true, no_write: true, governed_repair_write: false, promotion_allowed: false,
    router_profile_handoff: {
      profile_code: 'PERFIL-SYSTEMIC-ROOT-CAUSE-REPAIR-LF', channel: 'PROGRAMACION', business: 'LF',
      router_authorization_receipt: { profile_execution_allowed: true, effect_authority: false },
    },
  },
};
const db = new PGlite({ extensions: { pgcrypto } });
const config = { supabaseUrl: 'https://readback-fixture.invalid', serviceRoleKey: 'fixture-role', repository };
const judge = { type: 'EVALUATOR', code: 'CREACION_PERFIL_LF/MINI_JUDGE_CREACION_PERFIL_LF_EVALS_DEPTH_VALIDATION_V1' };
const current = {
  mode: 'CURRENT', components: [judge], include: ['EVIDENCE','DEPENDENCIES'],
  dependency_checks: [{ from: judge, relation: 'CONSUMED_BY', to: { type: 'OPERATION_STEP', code: 'CREACION_PERFIL_LF/j18' } }],
};
const pinned = {
  mode: 'PINNED', execution_id: executionId, components: [judge],
  include: ['PINNED_REVISION','CHECKPOINT','EVIDENCE'],
};

try {
  const { rows: [engine] } = await db.query('SHOW server_version');
  assert.match(engine.server_version, /^17\./);
  await db.exec(creatorFixture.setup);
  await db.exec('CREATE SCHEMA private; CREATE ROLE supabase_read_only_user;');
  await db.exec(await readFile(url(fixturePath + 'lf_component_readback_transport_fixture_v1.sql'), 'utf8'));
  await db.exec(`CREATE TABLE public.fixture_successor_proof (execution_id text PRIMARY KEY, revision_sha256 text);
    CREATE FUNCTION public.lf_open_successor_binding_valid_v1(text,text) RETURNS boolean LANGUAGE sql STABLE AS $$
      SELECT EXISTS(SELECT FROM public.fixture_successor_proof WHERE execution_id=$1 AND revision_sha256=$2)
    $$;
    CREATE FUNCTION public.lf_creator_pinned_revision_read_v1(text) RETURNS text LANGUAGE sql STABLE AS $$
      SELECT public.lf_creator_pinned_context_v1($1)->>'revision_sha256'
    $$;`);
  await db.exec(actualQualification);
  await db.query(`INSERT INTO public.lf_operation_execution(execution_id,operation_code,target_code,target_type,
      target_repo,target_path,status,created_by_execution_id,manifest,checkpoint_seq,checkpoint_payload)
    VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9::jsonb,3,'{"plan":"isolated"}')`, [
    executionId, child.operation_code, child.target_code, child.target_type, repository, child.target_path,
    child.status, actorId, child.manifest,
  ]);
  await db.query(`INSERT INTO public.lf_creator_execution_revision_pin_v1(execution_id,revision_sha256,evaluator_pins,fixture_context)
    SELECT $1,revision_sha256,evaluator_pins,fixture_context FROM public.lf_creator_execution_revision_pin_v1 WHERE execution_id='FIXTURE-OLD'`,
  [executionId]);
  await db.query('INSERT INTO public.fixture_successor_proof VALUES ($1,$2)', [executionId, revision]);
  await db.exec(migrationSource(readbackMigrationNames[0]));
  await db.exec('COMMIT');
  const capabilityMigrations = (await readdir(join(repo,'supabase/migrations')))
    .filter((name) => /^\d{14}_lf_component_capability_projection_v1\.sql$/.test(name));
  if (process.argv.includes('--capability-projection')) assert.equal(capabilityMigrations.length,1);
  for (const migration of capabilityMigrations) {
    await db.exec(await readFile(url('supabase/migrations/' + migration),'utf8'));
    await db.exec(`UPDATE public.lf_capability_binding SET binding_state='PINNED'
      WHERE execution_id='FIXTURE-OLD' AND capability_code='CAP_FIXTURE';
      INSERT INTO public.lf_capability_registry VALUES ('CAP_DEP_FIXTURE','ACTIVE');
      INSERT INTO public.lf_capability_version_registry VALUES ('CAP_DEP_FIXTURE','1.0.0',repeat('d',64),
        'RELEASED','src/dep','docs/dep','test/dep','{"dependencies":{}}');
      UPDATE public.lf_capability_version_registry SET manifest=jsonb_set(manifest,'{dependencies}',
        jsonb_build_object('dep',jsonb_build_object('capability_code','CAP_DEP_FIXTURE',
          'version','1.0.0','manifest_sha256',repeat('d',64)))) WHERE capability_code='CAP_FIXTURE' AND version='1.0.0'`);
    const cap = {type:'CAPABILITY',code:'CAP_FIXTURE'};
    const args = {mode:'PINNED',execution_id:'FIXTURE-OLD',keys:[{...cap,detail:true}],checks:[],
      include:['DEPENDENCIES','EVIDENCE'],page:{size:20,after:[]},comparisons:[{
        component:cap,base_revision_sha256:'1'.repeat(64),candidate_revision_sha256:'3'.repeat(64),
      }]};
    const { rows: [{ result }] } = await db.query('SELECT private.lf_component_readback_projection_v1($1::jsonb) result',[args]);
    const [component] = result.components;
    assert.equal(component.revision.manifest_sha256,'1'.repeat(64));
    assert.equal(component.activation.state,'PINNED');
    assert.equal(component.dependencies.items[0].declared_manifest_sha256,'d'.repeat(64));
    const [impact] = result.comparisons;
    assert.equal(impact.state,'INCOMPATIBLE');
    assert.deepEqual(impact.consumer_evidence.map((item) => item.sources),
      [['EXECUTION_BINDING'],['PROFILE_DECLARATION']]);
    assert.equal(impact.consumer_evidence[0].active_bindings,1);
    assert.ok(!JSON.stringify(impact).includes('FIXTURE-OLD'));
    console.log('PASS_LF_CAPABILITY_PROJECTION_EXACT_BASE_PG17');
  }
  const { rows: [acl] } = await db.query(`SELECT
      has_function_privilege('service_role','public.lf_component_readback_v1(text,jsonb,jsonb)','EXECUTE') AS bridge,
      has_function_privilege('anon','public.lf_component_readback_v1(text,jsonb,jsonb)','EXECUTE') AS anon,
      has_function_privilege('authenticated','public.lf_component_readback_v1(text,jsonb,jsonb)','EXECUTE') AS authenticated,
      has_function_privilege('supabase_read_only_user','public.lf_component_readback_v1(text,jsonb,jsonb)','EXECUTE') AS ro,
      has_function_privilege('service_role','private.lf_component_readback_projection_v1(jsonb)','EXECUTE') AS internal`);
  assert.deepEqual(acl, { bridge: true, anon: false, authenticated: false, ro: false, internal: false });
  await db.exec('BEGIN READ ONLY; SET LOCAL ROLE service_role');

  const calls = [];
  let actorReply = actor;
  let lastRpc;
  const fetchFn = async (address, init) => {
    const path = new URL(address);
    calls.push([init.method, path.pathname, path.searchParams.get('execution_id')]);
    assert.equal(init.headers.authorization, 'Bearer fixture-role');
    if (path.pathname === '/rest/v1/lf_operation_execution') {
      const id = path.searchParams.get('execution_id');
      assert.ok([executionId, actorId].map((value) => 'eq.' + value).includes(id));
      return Response.json([id === 'eq.' + executionId ? child : actorReply]);
    }
    assert.equal(path.pathname, '/rest/v1/rpc/lf_component_readback_v1');
    lastRpc = JSON.parse(init.body);
    const { p_authority_execution_id, p_caller, p_query } = lastRpc;
    const { rows: [row] } = await db.query('SELECT public.lf_component_readback_v1($1,$2::jsonb,$3::jsonb) result',
      [p_authority_execution_id, p_caller, p_query]);
    return Response.json(row.result);
  };
  const call = async (query, extra = {}, caller = identity) => {
    const response = await handleProfileContinuation(PROFILE_CREATOR_STEP_BATCH_ACTION, {
      action: PROFILE_CREATOR_STEP_BATCH_ACTION, execution_id: executionId,
      component_readback: { schema_version: 'LF_COMPONENT_READBACK_V1', authority_execution_id: executionId, query },
      ...extra,
    }, config, fetchFn, identity.workflow_sha, caller);
    return { status: response.status, result: await response.json() };
  };
  const ready = ({ status, result }) => {
    assert.equal(status, 200, JSON.stringify(result));
    assert.equal(result.outcome, 'COMPONENT_READBACK_READY');
    assert.equal(result.transport.database_queries, 3);
    assert.equal(result.transport.projection_rpcs, 1);
    assert.equal(result.transport.additional_model_calls, 0);
    assert.equal(result.write_executed, false);
    // Adaptive Harness client on the same reply: LF values carried verbatim, nothing recomputed or invented.
    assert.deepEqual(result.harness_consumption.components, result.component_readback.components);
    assert.equal(result.harness_consumption.mode, result.component_readback.mode);
    assert.equal(result.harness_consumption.lf_values_recomputed, false);
    assert.equal(result.harness_consumption.state_invented, false);
    if (result.component_readback.checkpoint) assert.equal(result.harness_consumption.checkpoint.resume_from,
      result.component_readback.checkpoint.payload_ref ? 'CHECKPOINT_PAYLOAD' : 'LEDGER_CURSOR');
    return result.component_readback;
  };

  const first = ready(await call(current));
  assert.equal(first.components[0].evidence.effective_judge.judge_sha, 'b'.repeat(64));
  assert.equal(first.dependency_checks[0].state, 'PRESENT');
  assert.deepEqual(lastRpc.p_caller, identity);
  assert.deepEqual(calls.map(([method,path]) => [method,path]), [
    ['GET','/rest/v1/lf_operation_execution'],['GET','/rest/v1/lf_operation_execution'],
    ['POST','/rest/v1/rpc/lf_component_readback_v1'],
  ]);
  const history = ready(await call(pinned));
  assert.equal(history.components[0].revision.sha256, 'a'.repeat(64));
  assert.equal(history.pinned_revision.sha256, revision);
  assert.deepEqual(history.checkpoint.payload_ref, { execution_id: executionId, seq: '3' });
  assert.equal(calls.length, 6);
  const beforeMixed = calls.length;
  assert.equal((await call(current, { steps: [] })).status, 400);
  assert.equal((await call(current, { phase4_checkpoint: {} })).status, 400);
  assert.equal((await call({ ...pinned, execution_id: predecessor })).status, 403);
  assert.equal(calls.length, beforeMixed);
  const unrelated = await call({ ...current, components: [{type:'OPERATION',code:'ACTUALIZACION_PERFIL_LF'}] });
  assert.equal(unrelated.result.code, 'READBACK_SCOPE_REQUIRED');
  assert.ok(!unrelated.result.component_readback);
  const otherCaller = await call(current, {}, { ...identity, workflow_ref: identity.workflow_ref + '-other' });
  assert.equal(otherCaller.result.code, 'READBACK_SCOPE_REQUIRED');
  actorReply = { ...actor, status: 'COMPLETED' };
  const invalidActor = await call(current);
  assert.equal(invalidActor.result.code, 'CREATOR_CONTINUITY_SUCCESSOR_RECEIPT_INVALID');
  assert.ok(!invalidActor.result.component_readback);
  actorReply = actor;
  await db.exec('ROLLBACK');
  await db.exec('DELETE FROM public.fixture_successor_proof');
  await db.exec('BEGIN READ ONLY; SET LOCAL ROLE service_role');
  const stale = await call(pinned);
  assert.equal(stale.result.code, 'CREATOR_CONTINUITY_QUALIFICATION_STALE');
  assert.ok(!stale.result.component_readback);
  console.log(JSON.stringify({
    result:'PASS_NATIVE_CREATOR_READBACK_PG17', pg:engine.server_version,
    authority:'governed successor fixture and canonical SQL qualification',
    cases:['CURRENT','PINNED','checkpoint ref','mixed payload','execution mismatch','scope','caller','actor','stale qualification','ACL'],
    authorized_request:{database_queries:3,projection_rpcs:1,additional_model_calls:0},
  }));
} finally {
  await db.close();
}
