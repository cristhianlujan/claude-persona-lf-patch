import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { decide, reserve, digest, issueIntent } from '../../../services/lf_p5c_creator_read/worker.mjs';

const repo = 'cristhianlujan/claude-persona-lf-patch';
const execution = 'EXEC-SKILL-0123456789ABCDEF';
const lane = 'P5C:CREATOR:READ';
const owner = 'codex:p5c:' + execution;
const operation = 'CREACION_PERFIL_LF';
const source = 'operational_source';
const asset = 'creator_asset';
const matrix = 'repo_matrix_read';
const path = 'gobernanza/repositorios/matriz_repos_lf.yaml';
const code = 'LF-P5C-CODEX-CREATOR-READ-V1';

function clean(step_id) {
  return { step_id, status: 'STEP_CLEAN_PASS' };
}

function snapshot() {
  return { execution, owner, lane, operation, status: 'IN_PROGRESS', receipts: {}, queue: [],
    ledger: [clean('init_execution'), clean('router')] };
}

function dispatch(step, id) {
  return { execution_id: execution, lane, dispatch_id: id, cursor_step: step, status: 'QUEUED' };
}

function claimed(state, step, id, fence) {
  const row = dispatch(step, id);
  row.status = 'CLAIMED';
  row.claimed_by = owner;
  state.queue.push(row);
  const lease = { owner: 'p5b:fixture', fence, expires_at: new Date(Date.now() + 120000).toISOString() };
  const packet = {
    schema_version: 'LF_HARNESS_AGENT_PACKET_V1', effect_authority: false,
    component: { component_code: code,
      revision_sha256: '16e8cdb59ec8f06601ff4c8a4af2023ac6a31c8a5051923f62859553fb9eca5c',
      contract_sha256: '0c152c828f9348b69454e429a17392adcc18a1770a84864f5ab5fb7ec0600cd5' },
    binding: { owner, lane, execution_id: execution, step_id: step, dispatch_id: id, event: 'PRODUCE',
      lease_fence: fence, lease_owner: lease.owner, lease_expires_at: lease.expires_at },
    contract: { evidence_schema_version: step === source ? 'LF_P5_CREATOR_SOURCE_V1' : 'LF_P5_CREATOR_MATRIX_V1' }
  };
  return { ...state, lease, claim: { packet, packet_sha256: digest(packet) } };
}

function consumed(state, result, next_cursor) {
  const { step_id, dispatch_id, lease_fence } = result.binding;
  const row = state.queue.find(d => d.dispatch_id === dispatch_id);
  row.status = 'DONE';
  state.ledger.push(clean(step_id));
  state.receipts[step_id] = { step_id, dispatch_id, lease_fence, execution_id: execution, next_cursor,
    outcome: 'CONSUMED', effect_authority: false, packet_sha256: result.packet_sha256,
    material_sha256: result.material_sha256, recorder_row_sha256: 'a'.repeat(64), transition_receipt_sha256: 'b'.repeat(64) };
}

function review(state) {
  const input = decide(state);
  assert.equal(input.action, 'REVIEW');
  return { step_id: input.step, accepted: true, assertions_checked: input.checks,
    input_sha256: digest(input.material), packet_sha256: input.packet_sha256 };
}

test('restart after each checkpoint, two offers and only one native asset request', t => {
  const folder = mkdtempSync(join(tmpdir(), 'p5c-'));
  t.after(() => rmSync(folder, { recursive: true }));
  const state = snapshot();
  const restart = () => structuredClone(state);
  const send = input => {
    const action = decide(input);
    assert.equal(reserve(action, folder).action, action.action);
    assert.equal(reserve(decide(structuredClone(input)), folder).action, 'RECONCILE');
    return action.body;
  };
  assert.equal(decide(state).action, 'WAIT');
  state.queue.push(dispatch(source, 11));
  assert.equal(send(restart()).op, 'agent_claim');
  state.queue.pop();
  const first = claimed(state, source, 11, 1);
  first.data = { operation_code: operation, status: 'PRODUCCION_CONTROLADA_READ_ONLY', source_paths: [path], source_repo: repo };
  first.review = review(first);
  consumed(state, send(first).agent_result, asset);
  state.queue.unshift({ ...dispatch(source, 10), status: 'SUPERSEDED' });
  assert.equal(decide(restart()).step, asset);
  const file = { repo, commit: 'a'.repeat(40), sha: 'b'.repeat(40) };
  const native = send({ ...restart(), data: { codigo_activo: 'ACT-0045', estado_operativo: 'APROBADO',
    estado_documental: 'APROBADO', tipo_activo: 'SKILL', runtime_estado: 'APROBADO_PRODUCCION_CONTROLADA_READ_ONLY' },
    file: { ...file, path: 'skills/profile_creator/SKILL.md' } });
  assert.equal(native.steps[0].step_id, asset);
  assert.equal(native.steps[0].evidence_payload.step_result, undefined);
  state.ledger.push(clean(asset));
  assert.equal(decide(restart()).action, 'WAIT');
  state.queue.push(dispatch(matrix, 12));
  assert.equal(send(restart()).op, 'agent_claim');
  state.queue.pop();
  const last = claimed(state, matrix, 12, 3);
  last.data = { operation_code: operation, status: 'ACTIVE', repo, branch: 'main', base_folder: 'profiles',
    artifact_type: 'PROFILE_PACK', destination_code: 'DEST_CREACION_PERFIL_LF_PROFILE_PACK_DEFAULT' };
  last.file = { ...file, path, content: '      - /profiles/' };
  last.review = review(last);
  consumed(state, send(last).agent_result, 'contract_read');
  assert.deepEqual(decide(restart()), { action: 'STOP', cursor: 'contract_read' });
  assert.equal(state.queue.filter(row => row.status === 'DONE').length, 2);
});

test('reject foreign execution, skipped asset, duplicated dispatch and wrong cursor', () => {
  const state = snapshot();
  state.queue.push(dispatch(matrix, 12));
  assert.throws(() => decide(state), /DISPATCH_MISMATCH/);
  state.queue.push(dispatch(source, 13));
  assert.throws(() => decide(state), /QUEUE_MISMATCH/);
  assert.throws(() => decide({ ...state, owner: 'other' }), /EXECUTION_MISMATCH/);
  state.ledger.push(clean(matrix));
  assert.throws(() => decide(state), /CURSOR_MISMATCH/);
});

test('reject stale fence, changed packet, missing source and review of different data', () => {
  const state = claimed(snapshot(), source, 11, 1);
  assert.throws(() => decide({ ...state, lease: { ...state.lease, fence: 2 } }), /LEASE_MISMATCH/);
  const changed = structuredClone(state);
  changed.claim.packet.binding.owner = 'other';
  assert.throws(() => decide(changed), /PACKET_MISMATCH/);
  state.data = { operation_code: operation, status: 'PRODUCCION_CONTROLADA_READ_ONLY', source_paths: [], source_repo: repo };
  assert.throws(() => decide(state), /SOURCE_MISMATCH/);
  state.data.source_paths.push(path);
  state.review = review(state);
  state.data.source_paths.push('changed');
  assert.throws(() => decide(state), /REVIEW_MISMATCH/);
});

test('read-only host reconciles the exact owner issue after a restart', () => {
  const state = snapshot();
  state.queue.push(dispatch(source, 11));
  const claim = decide(state);
  const intent = issueIntent(claim, []);
  assert.equal(intent.action, 'CLAIM');
  const issue = { title: intent.title, number: 37, author: 'cristhianlujan', state: 'open',
    labels: [], body: JSON.stringify(intent.body) };
  assert.deepEqual(issueIntent(decide(structuredClone(state)), [issue]),
    { action: 'RECONCILE', key: claim.key, number: 37, labeled: false });
  issue.labels.push(intent.label);
  assert.equal(issueIntent(claim, [issue]).labeled, true);
  assert.throws(() => issueIntent(claim, [issue, issue]), /DUPLICATE_INTENT/);
  assert.throws(() => issueIntent(claim, [{ ...issue, body: '{}' }]), /INTENT_MISMATCH/);
  assert.throws(() => issueIntent(claim, [{ ...issue, author: 'other' }]), /INTENT_MISMATCH/);
  assert.throws(() => issueIntent(claim, null), /ISSUE_READ_REQUIRED/);
});

test('a superseded dispatch permits a new offer but a live lease blocks the claim', () => {
  const state = snapshot();
  state.queue.push({ ...dispatch(source, 11), status: 'SUPERSEDED' }, dispatch(source, 12));
  assert.equal(decide(state).key, execution + ':12:claim');
  state.lease = { fence: 1, expires_at: new Date(Date.now() + 120000).toISOString() };
  assert.throws(() => decide(state), /LEASE_HELD/);
});
